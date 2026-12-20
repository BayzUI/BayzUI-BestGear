local ADDON, ns = ...

local type, pairs, next, tostring, setmetatable = type, pairs, next, tostring, setmetatable
local max = math.max

local Core, Rules = ns.Core, ns.Rules

local Compare = {}
ns.Compare = Compare

local KEPT = 240
local NONE, NO_SETS = {}, {}
local WEAK = { __mode = "k" }

local results
local seenStamp, seenLocale, seenSets, seenPreset, seenThreat
local baselines = setmetatable({}, WEAK)
local nothingWorn
local lastAnswer

local function forget()
    if results then results.wipe() end
    if next(baselines) then baselines = setmetatable({}, WEAK) end
    lastAnswer = nil
end

local function kept()
    results = results or ns.Stats.NewCache(KEPT)
    local db = ns.db
    local preset = db and db.capPreset or "raid"
    local threat = db and db.tankThreatShare or 0
    local stamp, locale, sets = ns.Score.Stamp(), ns.GetActiveLocale(), ns.Stats.SetStamp()
    if stamp ~= seenStamp or locale ~= seenLocale or sets ~= seenSets
        or preset ~= seenPreset or threat ~= seenThreat then
        forget()
        seenStamp, seenLocale, seenSets = stamp, locale, sets
        seenPreset, seenThreat = preset, threat
    end
    return results
end

function Compare.Held()
    if not results then return 0, KEPT end
    return results.size(), results.limit
end

Core.Listen("outfit", forget)
Core.Listen("spec", forget)
Core.Listen("score", forget)
Core.Listen("level", forget)

Core.Listen("item", function(_, id)
    if results and ns.Outfit.Wears(id) then forget() end
end)

local function baseline(outfit, profile, base)
    local byProfile = baselines[outfit]
    if not byProfile then
        byProfile = setmetatable({}, WEAK)
        baselines[outfit] = byProfile
    end
    local zero = byProfile[profile]
    if not zero then
        zero = { totals = ns.Outfit.Totals(outfit) }
        zero.points, zero.detail = ns.Score.Points(profile, zero.totals, base, nil, true)
        byProfile[profile] = zero
    end
    return zero
end

local afterTotals, withoutTotals, afterDetail, withoutDetail = {}, {}, {}, {}
local HANDS = { { "dpsMain", "main" }, { "dpsOff", "off" }, { "dpsRanged", "ranged" } }

local function statRows(before, after)
    local rows, keys = {}, ns.Stats.Keys
    for i = 1, #keys do
        local key = keys[i].key
        local delta = (after.stats[key] or 0) - (before.stats[key] or 0)
        if delta ~= 0 then rows[#rows + 1] = { key = key, label = ns.Stats.Label(key), delta = delta } end
    end
    for i = 1, #HANDS do
        local delta = (after.dps[HANDS[i][2]] or 0) - (before.dps[HANDS[i][2]] or 0)
        if delta ~= 0 then
            rows[#rows + 1] = { key = HANDS[i][1], label = ns.Stats.Label(HANDS[i][1]), delta = delta }
        end
    end
    return rows
end

local function partRows(before, after)
    local parts = {}
    for key, points in pairs(after) do
        local delta = points - (before[key] or 0)
        if delta ~= 0 then parts[key] = delta end
    end
    for key, points in pairs(before) do
        if after[key] == nil and points ~= 0 then parts[key] = -points end
    end
    return parts
end

function Compare.Item(linkOrID, opts)
    opts = type(opts) == "table" and opts or NONE
    local Stats, Outfit, Score = ns.Stats, ns.Outfit, ns.Score
    local rec, state = Stats.Item(linkOrID, opts.priority)
    if not rec then return nil, state end

    local player = ns.player
    local class = opts.class or player.class
    if not class then return nil, "loading" end
    if not Rules.specs[class] then return nil, "missing" end
    local own = class == player.class
    local index, source
    if opts.spec ~= nil then
        index, source = Core.Num(opts.spec), "chosen"
        if own then
            local active, how = Score.Active()
            if active == index then source = how end
        end
    elseif own then
        index, source = Score.Active()
    else
        index, source = 1, "default"
    end
    if not index or not Rules.Spec(class, index) then return nil, "missing" end

    local asked = Core.Num(opts.level)
    local nowLevel = (own and player.level) or asked or Rules.caps.level
    local ready = Outfit.Usable(rec, class, nowLevel) == true
    local level = Outfit.NeedLevel(rec, class, asked or nowLevel) or max(asked or nowLevel, rec.req or 0)

    local outfit = opts.outfit
    if not outfit then
        if own then
            outfit = Outfit.Worn()
        else
            nothingWorn = nothingWorn or Outfit.Make()
            outfit = nothingWorn
        end
    end

    local store = kept()

    local identity=rec.link or rec.id
    if rec.link and rec.link:match("|Hitem:%d+::::::::%d+:*|h") then
        identity=rec.id
        for _,id in pairs(outfit.ids) do
            if id==rec.id then identity=rec.link;break end
        end
    end
    local key = tostring(identity) .. "|" .. outfit.gen .. "|" .. class .. index .. "|" .. level
        .. "|" .. tostring(opts.slot or 0) .. (opts.detail and "|d" or "")
    local keep = opts.hints == nil
    local result = keep and store.get(key) or nil

    local epoch = Stats.Epoch(rec.id)
    if result and result.epoch == epoch then return result, "ready" end

    local profile = Score.Profile(class, index, level, opts.hints)
    local base = Score.Base(profile)
    local zero = baseline(outfit, profile, base)
    local placements = Outfit.Placements(outfit, rec, class, level)
    local options, best = {}, nil
    for i = 1, #placements do
        local placement = placements[i]
        if opts.slot == nil or placement.slot == opts.slot then
            local there = outfit.items[placement.slot]
            local option = { key = placement.key, slot = placement.slot, group = placement.group,
                label = placement.label, note = placement.note, blocked = placement.blocked, sets = NO_SETS, old = {} }
            if there then option.old[1] = there end
            for j = 1, #placement.clear do
                local other = outfit.items[placement.clear[j]]
                if other then option.old[#option.old + 1] = other end
            end
            if not placement.blocked then
                local after = Outfit.Totals(outfit, placement, false, afterTotals)
                local with, detail = Score.Points(profile, after, base, afterDetail, opts.detail)
                local without = Score.Points(profile, Outfit.Totals(outfit, placement, true, withoutTotals), base, withoutDetail)
                option.score, option.prior, option.delta = with - without, zero.points - without, with - zero.points
                if option.prior > 0 then option.percent = 100 * option.delta / option.prior end
                option.hit, option.oldHit, option.cap, option.second = detail.hit, zero.detail.hit, detail.cap, detail.second

                local changes, uncertain = Outfit.SetChanges(zero.totals, after)
                option.sets = changes
                option.same = there ~= nil and there.link == rec.link
                if there and there.enchant and not option.same then option.oldEnchant = there.enchant end
                local partial = rec.partial or uncertain or not base.known or zero.totals.loading
                for j = 1, #option.old do
                    local old = option.old[j]
                    if old.partial then partial = true end
                    if old ~= there and old.enchant then option.offEnchant = old.enchant end
                end
                for j = 1, #changes do
                    if not changes[j].known then partial = true end
                end
                option.partial = partial and true or false
                if opts.detail then
                    option.stats = statRows(zero.totals, after)
                    option.parts = partRows(zero.detail.parts, detail.parts)
                end

                if not best or option.delta > best.delta then best = option end
            end
            options[#options + 1] = option
        end
    end

    local wornRelic = outfit.items[18]
    result = {
        ready = ready, spec = profile.name, specIndex = index, specKey = profile.key, class = class, level = level,
        profileSource = source, options = options, best = best, item = rec, assumed = profile.assumed,
        partial = ((best and best.partial) or rec.partial) and true or false,
        unscored = (rec.unscored and not (best and #best.sets > 0)) and true or false,
        relic = profile.relics[rec.id], relicWorn = wornRelic and profile.relics[wornRelic.id] or nil,
        blocked = (not best and options[1]) and options[1].blocked or nil,
        outfitLoading = zero.totals.loading, epoch = epoch,
    }
    if keep then store.set(key, result) end
    return result, "ready"
end

local function wishes(make)
    local db, guid = ns.db, ns.player.guid
    if not db or not guid then return nil end
    if type(db.reviewWishes) ~= "table" then
        if not make then return nil end
        db.reviewWishes = {}
    end
    local book = db.reviewWishes[guid]
    if type(book) ~= "table" then
        if not make then return nil end
        book = {}
        db.reviewWishes[guid] = book
    end
    return book
end

function ns.IsReviewWish(id)
    id = Core.Num(id)
    if not id then return false end
    local book = wishes(false)
    if book ~= nil and book[id] == true then return true end
    local db = ns.db
    return type(db) == "table" and type(db.reviewWishes) == "table" and db.reviewWishes[id] == true
end

Compare.IsWish = ns.IsReviewWish

function Compare.SetWish(id, on)
    id = Core.Num(id)
    local book = id and wishes(true) or nil
    if not book then return false end
    local prev = book[id] == true or (type(ns.db) == "table" and type(ns.db.reviewWishes) == "table" and ns.db.reviewWishes[id] == true)
    if on == nil then on = not prev end
    local state = on and true or false
    book[id] = state and true or nil
    if not state and type(ns.db) == "table" and type(ns.db.reviewWishes) == "table" and ns.db.reviewWishes[id] == true then
        ns.db.reviewWishes[id] = nil
    end
    if state ~= prev and Core and Core.Tell then
        Core.Tell("wishlist", id, state)
    end
    return state
end

local askOpts, sixtyOpts, otherOpts = {}, {}, {}

local function shown(result)
    local list = result.shown
    if list then return list end
    list = result.options
    for i = 1, #list do
        if list[i].blocked then
            list = {}
            for j = 1, #result.options do
                if not result.options[j].blocked then list[#list + 1] = result.options[j] end
            end
            break
        end
    end
    result.shown = list
    return list
end

local function rankOf(answer, specIndex, id)
    answer.rank, answer.rankingComplete = nil, false
    local ranking = ns.Ranking
    if type(ranking) ~= "table" or type(ranking.Rank) ~= "function" then return end

    local ok, rank, complete = Core.Call(ranking.Rank, specIndex, id)
    rank = ok and Core.Num(rank) or nil
    if rank then answer.rank, answer.rankingComplete = rank, complete == true end
end

local function review(linkOrID, getter, arg1, arg2, detail)
    local db, player = ns.db, ns.player
    if not db or db.itemTooltip == false or ns.viewClass then return nil end
    if not player.class or not player.level then return nil end
    local key = Core.Str(linkOrID) or Core.Num(linkOrID)
    if not key then return nil end
    local slot
    if Core.Str(getter) == "GetInventoryItem" then
        if Core.Str(arg1) ~= "player" then return nil end
        slot = Core.Num(arg2)
        if not slot then return nil end
    end
    detail = (not Core.Secret(detail)) and detail == true

    local rec = ns.Stats.Item(key, 1)
    if not rec or not Rules.GroupsOf(rec.equipLoc) then return nil end
    local outfit = ns.Outfit.Worn()
    if next(outfit.loading) then return nil end
    if slot then

        local there = outfit.items[slot]
        if not there or there.id ~= rec.id then return nil end
        key = there.link or key
    end

    askOpts.slot, askOpts.detail, askOpts.priority = slot, detail, 1
    local current = Compare.Item(key, askOpts)
    if not current or not current.best then return nil end
    local top = Rules.caps.level
    local sixty
    if current.level < top and not current.unscored and (detail or not current.ready) then
        sixtyOpts.slot, sixtyOpts.detail, sixtyOpts.priority = slot, detail, 1
        sixtyOpts.level, sixtyOpts.spec = top, current.specIndex
        sixty = Compare.Item(key, sixtyOpts)
        if sixty and not sixty.best then sixty = nil end
    end

    local answer = lastAnswer
    if answer and answer.from == current and answer.fromSixty == sixty and answer.detail == detail then
        answer.wish = ns.IsReviewWish(current.item.id)
        rankOf(answer, current.specIndex, current.item.id)
        return answer
    end

    local headline = current.best
    if sixty and not current.ready then headline = sixty.best end
    answer = {
        verified = true, review = true, spec = current.spec, profileSource = current.profileSource,
        ready = current.ready, enchant = current.item.enchant, wish = ns.IsReviewWish(current.item.id),
        partial = (headline.partial or current.partial) and true or false,
        current = { level = current.level, best = current.best, options = shown(current) },
        from = current, fromSixty = sixty, detail = detail,
    }
    if not current.unscored then answer.score, answer.delta = headline.score, headline.delta end
    if sixty then answer.sixty = { level = sixty.level, best = sixty.best } end
    if detail and not current.unscored then
        local others, list = {}, Rules.specs[current.class]
        for index = 1, #list do
            if index ~= current.specIndex then
                otherOpts.slot, otherOpts.detail, otherOpts.priority = slot, false, 1
                otherOpts.level, otherOpts.spec = current.level, index
                local other = Compare.Item(key, otherOpts)
                if other and other.best then
                    others[#others + 1] = { spec = other.spec, level = other.level, best = other.best }
                end
            end
        end
        answer.others = others
    end
    rankOf(answer, current.specIndex, current.item.id)
    lastAnswer = answer
    return answer
end

function ns.PeekTooltipComparison(linkOrID, getter, arg1, arg2, detail)
    local ok, answer = Core.Call(review, linkOrID, getter, arg1, arg2, detail)
    if ok then return answer end
    return nil
end
