local ADDON, ns = ...

local type, pairs, tostring, tonumber, pcall = type, pairs, tostring, tonumber, pcall
local floor, abs, huge = math.floor, math.abs, math.huge
local format, sort = string.format, table.sort

local Core = ns.Core

local Window = {}
ns.Window = Window

local W

local TITLE = "BayzUI - Best Gear"
local NAME = "BayzUIBestGearFrame"
local WIDTH, HEIGHT, MIN_HEIGHT, MAX_HEIGHT = 1000, 604, 320, 1000
local LEFT_W, MID_W = 236, 392
local TOP, FOOT = 76, 18
local GROUP_ROW, ITEM_ROW, LINE_ROW = 38, 41, 20
local MAX_SPECS, MAX_OPTIONS = 4, 3
local NO_STATE = { complete = false, pending = 0, building = false, stale = false }
local TOPICS = { "ranking", "outfit", "filters", "spec", "level", "class-view", "catalog", "item", "sources" }

local TONES = {
    plain = { 1, 1, 1 }, dim = { 0.62, 0.62, 0.62 }, good = { 0.35, 0.9, 0.4 }, bad = { 1, 0.42, 0.36 },
    gold = { 1, 0.827, 0.373 }, blue = { 0.5, 0.74, 1 }, warn = { 1, 0.7, 0.3 },
}

local window
local state = {
    pinned = false, spec = nil,
    classSpec = 1,
    mode = "now",
    group = nil,
    picks = {},
    options = {},
    want = false,
    asked = false,
    greeted = false,
}

local function put(owner, name, text)
    local shown = owner.shown
    if shown[name] == text then return end
    shown[name] = text
    owner[name]:SetText(text or "")
end

local function tone(owner, name, key)
    local tones = owner.tones
    if tones[name] == key then return end
    tones[name] = key
    local c = TONES[key] or TONES.plain
    owner[name]:SetTextColor(c[1], c[2], c[3])
end

local function visible(region, on)
    on = on and true or false
    if region:IsShown() ~= on then region:SetShown(on) end
end

local function text(parent, font, justify)
    local region = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    region:SetJustifyH(justify or "LEFT")
    region:SetWordWrap(false)
    return region
end

local function points(n) return format("%.1f", n) end
local function gain(n) return format("%+.1f", n) end

local function percent(p)
    if p > 300 then return ns.T("+300% 이상", "+300% or more") end
    return format("%+.1f%%", p)
end

local function change(n)
    if n == floor(n) then return format("%+d", ns.Text.Whole(n)) end
    return format("%+.1f", n)
end

local function className(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    local name = type(names) == "table" and Core.Str(names[class]) or nil
    return name or class or ""
end

local function viewSpec()
    local class = ns.viewClass or ns.player.class
    local list = class and ns.Rules.specs[class] or nil
    local count = list and #list or 0
    local index
    if ns.viewClass then
        index = state.classSpec
    elseif state.pinned then
        index = state.spec
    else
        index = ns.Score.Active()
    end
    if type(index) ~= "number" or index < 1 or index > count then index = 1 end
    return index, class
end

function Window.View()
    local spec, class = viewSpec()
    return class, spec, state.mode
end

local function ranking(name)
    local module = ns.Ranking
    local fn = type(module) == "table" and module[name] or nil
    if type(fn) == "function" then return fn end
    return nil
end

local function groupEntries(spec)
    local slots = ranking("Slots")
    if slots then
        local ok, list = Core.Call(slots, spec)
        if ok and type(list) == "table" and #list > 0 then return list end
    end

    local list, groups = {}, ns.Rules.groups
    for i = 1, #groups do list[i] = { group = groups[i].key, gain = 0, complete = false, pending = 0 } end
    return list
end

local function groupRows(spec, group)
    local get = ranking("Get")
    if not (get and group) then return nil, NO_STATE end
    local ok, rows, st = Core.Call(get, spec, group, state.mode)
    if not ok then return nil, NO_STATE end
    if type(rows) ~= "table" then rows = nil end
    return rows, type(st) == "table" and st or NO_STATE
end

function Window.Best()
    local out = {}
    local list = groupEntries((viewSpec()))
    for i = 1, #list do
        local best = list[i].best
        if type(best) == "table" and list[i].complete then out[#out + 1] = best.link or best.id end
    end
    return out
end

local HEAD_OWNED = { key = "#owned", header = true, ko = "보유", en = "Owned" }
local HEAD_GET = { key = "#get", header = true, ko = "획득 후보", en = "To get" }

local function candidates(rows, classView)
    local out, n = {}, 0
    if not rows then return out, 0, 0 end
    local db = ns.db
    local most = db and tonumber(db.perSlot) or 3
    if most < 2 then most = 2 elseif most > 10 then most = 10 end
    local upgradesOnly = db ~= nil and db.upgradeOnly == true and not classView
    local owned, hidden = 0, 0
    if not classView then
        for pass = 1, 2 do
            for i = 1, #rows do
                local row = rows[i]
                local mine = row.worn or row.owned
                if mine and (pass == 1) == (row.worn and true or false) then
                    if row.worn or not upgradesOnly or row.upgrade then
                        if owned == 0 then
                            n = n + 1
                            out[n] = HEAD_OWNED
                        end
                        owned = owned + 1
                        n = n + 1
                        out[n] = row
                    end
                end
            end
        end
    end
    local got = 0
    for i = 1, #rows do
        local row = rows[i]
        if classView or not (row.worn or row.owned) then
            if upgradesOnly and not row.upgrade then
                hidden = hidden + 1
            elseif got < most then
                if got == 0 then
                    n = n + 1
                    out[n] = HEAD_GET
                end
                got = got + 1
                n = n + 1
                out[n] = row
            end
        end
    end
    return out, owned + got, hidden
end

local function firstChoice(items)
    local first
    for i = 1, #items do
        local item = items[i]
        if not item.header then
            if not (item.worn or item.owned) then return item.id end
            first = first or item.id
        end
    end
    return first
end

local function find(items, id)
    if id == nil then return nil end
    for i = 1, #items do
        if not items[i].header and items[i].id == id then return items[i] end
    end
    return nil
end

local BLOCKED = {
    class = { "착용할 수 없는 장비입니다.", "Your class cannot wear this." },
    level = { "아직 착용할 수 없는 레벨입니다.", "Not wearable at this level yet." },
    unique = { "고유 장비라 함께 착용할 수 없습니다.", "Unique: cannot be worn together." },
}

local function rankText(row, st)
    if not st.complete then return ns.T("순위 확인 중", "Checking rank"), "dim" end
    local rank = Core.Num(row.rank)
    if not rank or rank < 1 then return "", "dim" end
    if row.bis == 2 then return "BiS", "gold" end
    local place = ns.F("%d위", "#%d", rank)
    if row.bis == 1 then return "BiS* " .. place, "gold" end
    return place, "plain"
end

local function hitSentence(class, spec, option)
    local rule = ns.Rules.Spec(class, spec)
    local values = rule and rule.values
    if type(values) ~= "table" or type(option.hit) ~= "number" or type(option.cap) ~= "number" then return nil end
    if option.cap == huge or option.cap ~= option.cap then return nil end
    if values.hit then return ns.F("적중 %.1f%% / 상한 %d%%", "Hit %.1f%% / cap %d%%", option.hit, option.cap) end
    if values.spellHit then
        return ns.F("주문 적중 %.1f%% / 상한 %d%%", "Spell hit %.1f%% / cap %d%%", option.hit, option.cap)
    end
    return nil
end

local function detail(row, st, class, spec, classView, optionKey)
    local lines, n = {}, 0
    local function add(line)
        n = n + 1
        lines[n] = line
        return line
    end
    local function head(key, ko, en) add({ key = key, head = true, left = ns.T(ko, en) }) end

    local opts = { spec = spec, level = Core.Num(row.level) or ns.player.level, detail = true }
    if classView then opts.class = class end
    local id = row.id
    local ok, result, how = Core.Call(ns.Compare.Item, row.link or id, opts)
    if not ok then result, how = nil, "missing" end
    if not result then
        if how == "loading" or how == "silent" then
            add({ key = "wait", left = ns.T("아이템 정보를 불러오는 중입니다...", "Loading item info..."), tone = "dim" })
        else
            add({ key = "wait", left = ns.T("아이템 정보 없음", "No item data"), tone = "dim" })
        end
        return lines, nil, nil
    end

    local options, option = result.options, nil
    for i = 1, #options do
        if options[i].key == optionKey then option = options[i] end
    end
    option = option or result.best or options[1]
    if not option then return lines, result, nil end

    local place, placeTone
    if st then place, placeTone = rankText(row, st) end
    if option.blocked then
        local why = BLOCKED[option.blocked] or BLOCKED.class
        add({ key = "score", left = ns.T(why[1], why[2]), tone = "bad" })
    elseif classView then
        add({ key = "score", left = ns.F("점수 %.1f", "Score %.1f", option.score), right = place, rightTone = placeTone })
        add({ key = "view", left = ns.T("다른 직업 보기: 지금 장비와 비교하지 않습니다.",
            "Other class preview: not compared with your gear."), tone = "dim" })
    elseif option.same then
        add({ key = "score", left = ns.T("지금 착용 중인 장비입니다.", "You are wearing this item."), tone = "blue",
            right = place, rightTone = placeTone })
    else
        local words = ns.F("점수 %+.1f", "Score %+.1f", option.delta)
        if option.percent then words = words .. " (" .. percent(option.percent) .. ")" end
        add({ key = "score", left = words, tone = option.delta > 0 and "good" or (option.delta < 0 and "bad" or "plain"),
            right = place, rightTone = placeTone })
        add({ key = "points", tone = "dim", left = ns.F("추정 점수: 이 아이템 %.1f / 착용 중 %.1f",
            "Est. score: this item %.1f / equipped %.1f", option.score, option.prior) })
    end
    if result.level and ns.player.level and result.level > ns.player.level then
        add({ key = "level", left = ns.F("레벨 %d 기준", "Based on level %d", result.level), tone = "warn" })
    end
    if result.unscored then
        add({ key = "unscored", tone = "warn", left = ns.T("점수로 나타낼 수 없는 효과만 있습니다.",
            "Only has effects no score stands for.") })
    elseif option.partial or result.partial then
        add({ key = "partial", tone = "dim", left = ns.T("점수에 넣지 못한 값이 있습니다.", "Some values are not in the score.") })
    end
    if option.note then add({ key = "note", left = option.note, tone = "warn" }) end
    if ns.Rules.notTankItems and ns.Rules.notTankItems[id] then
        local specRule = ns.Rules.Spec(class, spec)
        if specRule and specRule.role == "tank" then
            add({ key = "tankwarn", left = ns.T("주의: 발동 효과로 위협 수준이 초기화되어 탱커에게 부적합합니다.",
                "Warning: Proc drops threat / banishes - unsafe for tanks."), tone = "bad" })
        end
    end

    if not classView and not option.blocked then
        local old = option.old
        if #old == 0 then
            add({ key = "old", left = ns.T("현재 이 슬롯: 비어 있음", "This slot is currently empty"), tone = "dim" })
        end
        for i = 1, #old do
            local rec = old[i]
            add({ key = "old" .. i, item = rec.link or rec.id, tone = "dim",
                left = ns.T("지금 장비", "Current gear") .. ": " .. (rec.name or ns.T("불러오는 중…", "Loading…")) })
        end
        local enchant = option.oldEnchant or option.offEnchant
        if enchant then
            add({ key = "enchant", tone = "dim", tip = enchant,
                left = ns.F("지금 장비의 마법부여: %s", "Enchant on current gear: %s", enchant) })
        end
    end

    if not option.blocked then

        if classView then
            head("#stats", "능력치", "Stats")
        else
            head("#stats", "능력치 변화", "Stat changes")
        end
        local stats = option.stats or {}
        if #stats == 0 then
            add({ key = "nostats", left = ns.T("바뀌는 능력치가 없습니다.", "No stats change."), tone = "dim" })
        end
        for i = 1, #stats do
            local stat = stats[i]
            add({ key = "s:" .. stat.key, left = stat.label or stat.key, right = change(stat.delta),
                rightTone = stat.delta > 0 and "good" or "bad" })
        end

        local parts, order = option.parts, {}
        if type(parts) == "table" then
            for key, worth in pairs(parts) do
                if type(worth) == "number" and worth ~= 0 then order[#order + 1] = key end
            end
            sort(order, function(a, b)
                local x, y = abs(parts[a]), abs(parts[b])
                if x ~= y then return x > y end
                return a < b
            end)
        end
        if #order > 0 and not classView then
            head("#why", "점수 차이가 큰 능력치", "What moves the score most")
            for i = 1, #order do
                if i > 2 then break end
                local key = order[i]
                add({ key = "w:" .. key, left = ns.Stats.Label(key) or key, right = gain(parts[key]),
                    rightTone = parts[key] > 0 and "good" or "bad",
                    contribution = math.max(2, floor(90 * abs(parts[key]) / abs(parts[order[1]]) + .5)) })
            end
        end

        local sentence = hitSentence(class, spec, option)
        if sentence then
            local moved = type(option.oldHit) == "number" and option.hit - option.oldHit or 0
            add({ key = "hit", left = sentence, right = moved ~= 0 and format("%+.1f%%", moved) or nil,
                rightTone = moved > 0 and "good" or "bad" })
        end

        local sets = option.sets or {}
        if #sets > 0 then head("#sets", "세트 효과", "Set bonuses") end
        for i = 1, #sets do
            local set = sets[i]
            local on = (tonumber(set.change) or 0) > 0
            local name = set.name or ns.T("불러오는 중…", "Loading…")
            local words = (on and "+ " or "- ") .. name .. " (" .. tostring(set.count or "?") .. ")"
            local effect = set.effect
            if effect and effect ~= "" then words = words .. ": " .. effect end
            add({ key = "set:" .. tostring(set.setID) .. ":" .. tostring(set.count), left = words, tone = on and "good" or "bad",
                tip = effect, title = name })
        end
    end

    local rec = result.item
    local effects = rec and rec.effects or nil
    if type(effects) == "table" and #effects > 0 then
        head("#effects", "점수에 넣지 않은 효과", "Effects not in the score")
        for i = 1, #effects do
            add({ key = "e:" .. i, left = effects[i], tip = effects[i], tone = "plain" })
        end
    end

    if not option.blocked and ns.Recommend and type(ns.Recommend.EnchantsFor) == "function" then
        local enchGroup = row.group or state.group
        local enchants = enchGroup and ns.Recommend.EnchantsFor(class, spec, enchGroup, result.item, opts.level) or nil
        if enchants and #enchants > 0 then
            head("#enchants", "추천 마법부여", "Recommended enchants")
            for i = 1, #enchants do
                local e = enchants[i]
                add({
                    key = "ench:" .. i,
                    left = e.name .. "  |cff9aa8b6(" .. e.source .. ")|r",
                    right = gain(e.score),
                    rightTone = "good",
                    tip = e.name .. "\n" .. e.source,
                    title = ns.T("추천 마법부여", "Recommended enchant"),
                })
            end
        end
    end

    head("#sources", "획득처", "Source")
    local Sources = ns.Sources
    local rows, complete = Sources.Of(id)
    local shownRows = 0
    if rows then
        for i = 1, #rows do
            local source = rows[i]
            if source.kind ~= "unknown" and Sources.Open(source, id) then
                shownRows = shownRows + 1
                local words = Sources.Text.Detailed(source)
                add({ key = "src:" .. i, left = words, tip = words, source = source, map = source.kind ~= "craft",
                    id = id, link = row.link })
                if source.kind == "craft" then
                    local more = Sources.Text.CraftLines(id)
                    for j = 1, #(more or {}) do
                        add({ key = "craft:" .. i .. ":" .. j, left = more[j], tip = more[j], tone = "dim" })
                    end
                end
            end
        end
    end
    if shownRows == 0 then
        if not rows and complete == false then
            add({ key = "src:wait", left = Sources.Text.LOADING(), tone = "dim" })
        else
            add({ key = "src:none", left = Sources.Text.Compact(nil, id), tone = "dim" })
        end
    end
    return lines, result, option
end

local function refreshNow()
    if window then window:RefreshNow() end
end

local function mapFinder()
    return type(ns.OpenInMapFinder) == "function"
end

local function findOnMap(id, rows, link)
    if not mapFinder() then return false end
    if not rows then rows = ns.Sources.Of(id) end
    Core.Call(ns.OpenInMapFinder, ns, id, { src = rows or {} }, link)
    return true
end

local function shareLink(link)
    if type(link) ~= "string" then return false end
    local util = ChatFrameUtil
    local insert = (type(util) == "table" and util.InsertLink) or ChatEdit_InsertLink
    if type(insert) ~= "function" then return false end
    local ok, done = pcall(insert, link)
    return ok and done and true or false
end

local function chatLink(item)
    if type(item.link) == "string" then return item.link end
    if type(item.id) == "number" then
        local fn = (C_Item and C_Item.GetItemInfo) or (type(GetItemInfo) == "function" and GetItemInfo)
        if fn then
            local ok, _, live = pcall(fn, item.id)
            if ok and type(live) == "string" and live:find("|Hitem:", 1, true) then return live end
        end
        if ns.Stats then return ns.Stats.Link(item.id) end
    end
end

local function modified(action, fallback)
    if type(IsModifiedClick) == "function" then return IsModifiedClick(action) and true or false end
    return type(fallback) == "function" and fallback() and true or false
end

local function pickGroup(key)
    if key == nil or key == state.group then return end
    state.group, state.want = key, true
    refreshNow()
end

local function pickItem(id)
    if id == nil or not state.group then return end
    state.picks[state.group] = id
    refreshNow()
end

local function pickSpec(index)
    if ns.viewClass then
        state.classSpec = index
    else
        local own = ns.Score.Active()
        state.pinned, state.spec = index ~= own, index
    end
    state.want = true
    local class, spec = Window.View()
    Core.Tell("view", class, spec)
    refreshNow()
end

local function pickMode(mode)
    if mode == state.mode then return end
    state.mode, state.want = mode, true
    refreshNow()
end

local function pickClass(class)
    local set = ranking("SetViewClass")
    if set then Core.Call(set, class) end
end

local function pickOption(at)
    local win = window
    local key = win and win.optionKeys[at]
    if not (key and win.detailId) then return end
    state.options[win.detailId] = key
    refreshNow()
end

function Window.ModifiedItem(item)
    if modified("CHATLINK", IsShiftKeyDown) then return shareLink(chatLink(item)) end
    if modified("DRESSUP", IsControlKeyDown) and ns.TryOn and ns.TryOn.Open then
        Core.Call(ns.TryOn.Open, { item.link or item.id })
        return true
    end
    return false
end

local function clickCandidate(item, mouseButton)
    if item.header then return end
    if mouseButton == "RightButton" then
        findOnMap(item.id, nil, item.link)
        return
    end
    if Window.ModifiedItem(item) then return end
    if window then window.cands:Select(item.id) end
end

local function clickLine(line)
    if line.source and line.map then findOnMap(line.id, { line.source }, line.link) end
end

local function openOther(name, method, ...)
    local module = ns[name]
    local fn = type(module) == "table" and module[method] or nil
    if type(fn) == "function" then return Core.Call(fn, ...) end
    return false
end

local SLOT_ART = {
    HEAD = "Head", NECK = "Neck", SHOULDER = "Shoulder", CLOAK = "Chest", CHEST = "Chest",
    HAND = "Hands", WRIST = "Wrists", WAIST = "Waist", LEGS = "Legs", FEET = "Feet", FINGER = "Finger",
    TRINKET = "Trinket", MAIN1H = "MainHand", MAIN2H = "MainHand", OFF = "SecondaryHand", RANGED = "Ranged",
}
local CLASS_ART = {
    WARRIOR = "Ability_Warrior_DefensiveStance", PALADIN = "Spell_Holy_SealOfMight",
    HUNTER = "Ability_Hunter_BeastTaming", ROGUE = "Ability_BackStab", PRIEST = "Spell_Holy_PowerWordShield",
    SHAMAN = "Spell_Nature_Lightning", MAGE = "Spell_Frost_FrostBolt02", WARLOCK = "Spell_Shadow_Metamorphosis",
    DRUID = "Ability_Druid_Maul",
}
local function fill(parent, layer, level, r, g, b, alpha)
    local t = parent:CreateTexture(nil, layer, nil, level)
    t:SetColorTexture(r, g, b, alpha)
    return t
end

local function inset(t, frame, left, top, right, bottom)
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
    t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -right, bottom)
    return t
end

local function frameIcon(parent, icon, warm)
    local edge = fill(parent, "BACKGROUND", 4, .04, .055, .09, 1)
    inset(edge, icon, -2, -2, -2, -2)
    local rim = fill(parent, "BACKGROUND", 5, .44, .54, .67, .9)
    inset(rim, icon, -1, -1, -1, -1)
    if warm then rim:SetColorTexture(.94, .69, .27, 1) end
    return rim, edge
end

local function glyph(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexCoord(.07, .93, .07, .93)
    return icon
end

local function art(owner, key, path)
    if owner.shown[key] == path then return end
    owner.shown[key] = path
    owner[key]:SetTexture(path)
end

local function slotArt(key)
    return "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (SLOT_ART[key] or "Chest")
end

local function paneBand(parent, height)
    local fillBar = fill(parent, "BACKGROUND", 2, .073, .103, .166, .96)
    fillBar:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -2)
    fillBar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -2)
    fillBar:SetHeight(height - 2)
    local rule = fill(parent, "BACKGROUND", 3, .55, .71, .91, .46)
    rule:SetPoint("BOTTOMLEFT", fillBar, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", fillBar, "BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    return fillBar
end

local function striped(row)
    local shade = fill(row, "BACKGROUND", -3, .04, .058, .105, .38)
    inset(shade, row, 0, 0, 0, 1)
    local divider = fill(row, "BACKGROUND", -2, .055, .072, .12, .65)
    divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    divider:SetHeight(1)
    row.shade = shade
end

local function badge(row, label)
    local bg = fill(row, "BACKGROUND", 3, .43, .27, .075, .94)
    inset(bg, label, -3, -1, -3, -1)
    local cap = fill(row, "BACKGROUND", 4, 1, .75, .19, .85)
    cap:SetPoint("TOPLEFT", bg, "TOPLEFT")
    cap:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT")
    cap:SetWidth(2)
    row.badge, row.cap = bg, cap
end

local function goldMark(row, on)
    visible(row.badge, on)
    visible(row.cap, on)
end

local function groupCreate(row)
    row.shown, row.tones = {}, {}
    striped(row)
    row.slot = glyph(row, 28)
    row.slot:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.slot:SetAlpha(.72)
    row.slotRim, row.slotEdge = frameIcon(row, row.slot)
    row.name = text(row, "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 44, -3)
    row.name:SetWidth(111)
    row.gain = text(row, nil, "RIGHT")
    row.gain:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -3)
    row.gain:SetWidth(58)
    row.none = text(row, "GameFontDisableSmall")
    row.none:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 44, 5)
    row.none:Hide()
    row.a = W.Item(row, { size = 28, width = 171, height = 16 })
    row.a:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 44, 4)
    row.a.icon:ClearAllPoints()
    row.a.icon:SetPoint("CENTER", row.slot, "CENTER", 0, 0)
    row.a.name:ClearAllPoints()
    row.a.name:SetAllPoints(row.a)
    row.b = W.Item(row, { size = 14, width = 171, height = 16 })
    row.b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 76, 3)
    row.b:SetWidth(139)
    row.b:Hide()
    row.wide = true
end

local function wornCell(row, name, rec)
    local cell = row[name]
    local id, link = rec and rec.id or nil, rec and rec.link or nil
    if row.shown[name] ~= (link or id) then
        row.shown[name] = link or id
        cell:SetItem(id, link)
    end
    visible(cell, rec ~= nil)
end

local function groupDraw(row, slot, index)
    visible(row.shade, index % 2 == 0)
    art(row, "slot", slotArt(slot.group))
    local group = ns.Rules.Group(slot.group)
    put(row, "name", group and ns.T(group.ko, group.en) or tostring(slot.group))
    local worn = type(slot.worn) == "table" and slot.worn or nil
    local first, second = worn and worn[1] or nil, worn and worn[2] or nil
    local wide = second == nil
    if row.wide ~= wide then
        row.wide = wide
        visible(row.slotRim, wide)
        visible(row.slotEdge, wide)
        row.a:ClearAllPoints()
        row.a.icon:ClearAllPoints()
        row.a.name:ClearAllPoints()
        row.name:ClearAllPoints()
        row.gain:ClearAllPoints()
        row.a:SetWidth(wide and 171 or 139)
        row.a.icon:SetSize(wide and 28 or 14, wide and 28 or 14)
        if wide then
            row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 44, -3)
            row.gain:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -3)
            row.a:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 44, 4)
            row.a.icon:SetPoint("CENTER", row.slot, "CENTER", 0, 0)
            row.a.name:SetAllPoints(row.a)
        else
            row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -4)
            row.gain:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 6, 4)
            row.a:SetPoint("TOPLEFT", row, "TOPLEFT", 76, -3)
            row.a.icon:SetPoint("LEFT", row.a, "LEFT")
            row.a.name:SetPoint("LEFT", row.a.icon, "RIGHT", 5, 0)
            row.a.name:SetPoint("RIGHT", row.a, "RIGHT", 0, 0)
        end
        row.done = nil
    end
    wornCell(row, "a", first)
    wornCell(row, "b", second)
    visible(row.slot, wide and not first)
    local empty = first == nil and not ns.viewClass
    if empty then put(row, "none", ns.T("빈 슬롯", "Empty slot")) end
    visible(row.none, empty)

    local best = slot.best
    if row.done ~= slot.complete or not row.drawn or row.drawn ~= (wide and 1 or 2) then
        row.drawn = wide and 1 or 2
        row.done = slot.complete
        row.name:SetWidth(not wide and 66 or slot.complete and 111 or 77)
        row.gain:SetWidth(not wide and 66 or slot.complete and 58 or 92)
    end
    if not slot.complete then
        put(row, "gain", ns.T("순위 확인 중", "Checking rank"))
        tone(row, "gain", "dim")
    elseif type(best) == "table" and not ns.viewClass and type(slot.gain) == "number" and slot.gain > 0 then
        put(row, "gain", gain(slot.gain))
        tone(row, "gain", "good")
    else
        put(row, "gain", "")
    end
end

local function candidateCreate(row, list)
    row.shown, row.tones, row.list = {}, {}, list
    striped(row)
    row.wornTint = inset(fill(row, "BACKGROUND", -1, .17, .45, .78, .24), row, 0, 0, 0, 1)
    row.betterTint = inset(fill(row, "BACKGROUND", -1, .055, .49, .32, .21), row, 0, 0, 0, 1)
    row.banner = inset(fill(row, "BACKGROUND", 2, .074, .103, .168, .98), row, 0, 2, 0, 2)
    row.medal = glyph(row, 20)
    row.medal:SetPoint("LEFT", row, "LEFT", 9, 0)
    row.head = text(row, "GameFontNormal")
    row.head:SetPoint("LEFT", row, "LEFT", 37, 0)
    row.head:SetWidth(174)
    row.head:SetTextColor(TONES.gold[1], TONES.gold[2], TONES.gold[3])
    row.summary = text(row, "GameFontHighlightSmall", "RIGHT")
    row.summary:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.summary:SetWidth(151)
    row.cell = W.Item(row, { size = 28, width = 215, height = 18 })
    row.cell:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -3)
    row.cell.icon:ClearAllPoints()
    row.cell.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.cell.name:ClearAllPoints()
    row.cell.name:SetPoint("TOPLEFT", row, "TOPLEFT", 45, -5)
    row.cell.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -139, -5)
    frameIcon(row.cell, row.cell.icon)
    row.gain = text(row, nil, "RIGHT")
    row.gain:SetPoint("TOPRIGHT", row, "TOPRIGHT", -7, -5)
    row.gain:SetWidth(128)
    row.rank = text(row, nil, "CENTER")
    row.rank:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 46, 6)
    row.rank:SetWidth(62)
    badge(row, row.rank)
    row.req = text(row, nil)
    row.req:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 120, 6)
    row.req:SetWidth(80)
    row.source = text(row, "GameFontDisableSmall")
    row.source:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 205, 6)
    row.source:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -7, 6)
end

local function candidateKind(row, kind)
    if row.kind == kind then return end
    row.kind = kind
    local head = kind == "head"
    row.head:SetShown(head)
    row.summary:SetShown(head)
    row.banner:SetShown(head)
    row.medal:SetShown(head)
    if head then goldMark(row, false) end
    row.cell:SetShown(not head)
    row.gain:SetShown(not head)
    row.rank:SetShown(not head)
    row.req:SetShown(not head)
    row.source:SetShown(not head)
    row:EnableMouse(not head)
    if head then
        row.wornTint:Hide()
        row.betterTint:Hide()
    end
end

local function candidateDraw(row, item, index)
    visible(row.shade, index % 2 == 0)
    if item.header then
        candidateKind(row, "head")
        put(row, "head", ns.T(item.ko, item.en))
        local own = item == HEAD_OWNED
        local count = own and row.list.ownedCount or row.list.targetCount
        put(row, "summary", row.list.slotName .. "  ·  " .. count)
        art(row, "medal", "Interface\\Icons\\" .. (own and "INV_Misc_Bag_08" or "INV_Misc_TreasureChest04a"))
        return
    end
    candidateKind(row, "item")
    local list = row.list
    local st, classView = list.state or NO_STATE, list.classView
    local shownAs = item.link or item.id
    if row.shown.cell ~= shownAs then
        row.shown.cell = shownAs
        row.cell:SetItem(item.id, item.link)
    end

    local worn = item.worn and not classView
    local words, key
    if item.blocked == "class" then
        words, key = ns.T("다른 직업 전용", "Other class only"), "dim"
    elseif classView then
        words, key = type(item.score) == "number" and ns.F("점수 %.1f", "Score %.1f", item.score) or "", "plain"
    elseif worn then
        words, key = ns.T("착용 중", "Equipped"), "blue"
    elseif item.relic and type(item.delta) ~= "number" then
        words, key = ns.T("역할 효과", "Role effect"), "plain"
    elseif type(item.delta) == "number" then
        words = gain(item.delta)
        if type(item.percent) == "number" then words = words .. " (" .. percent(item.percent) .. ")" end
        if item.partial then words = "~ " .. words end
        key = item.upgrade and "good" or (item.delta < 0 and "bad" or "plain")
    else
        words, key = "", "plain"
    end
    put(row, "gain", words)
    tone(row, "gain", key)

    local place, placeTone = rankText(item, st)
    put(row, "rank", place)
    tone(row, "rank", placeTone)
    goldMark(row, placeTone == "gold")

    local req = Core.Num(item.req) or 0
    put(row, "req", req > 0 and ns.F("요구 %d", "Req. %d", req) or ns.T("요구 없음", "No level req."))
    tone(row, "req", (item.future or item.ready == false) and "warn" or "dim")
    local source = ns.Sources.Text.Compact(item.source, item.id)
    put(row, "source", source)
    if source and row.source.IsTruncated and row.source:IsTruncated() then

        local short = source:gsub("^퀘스트:%s*", ""):gsub("^Quest:%s*", "")
        if short ~= source then put(row, "source", short) end
    end

    visible(row.wornTint, worn)
    visible(row.betterTint, not worn and not classView and item.upgrade == true)
end

local function candidateClear(row)

    row.shown.cell = nil
    row.cell:SetItem(nil)
end

local HEAD_ICON = {
    ["#stats"] = "INV_Misc_Book_09", ["#why"] = "Ability_Warrior_InnerRage", ["#sets"] = "INV_Chest_Plate04",
    ["#effects"] = "Spell_Holy_MagicalSentry", ["#enchants"] = "Trade_Engraving", ["#sources"] = "INV_Misc_Map_01",
}
local function lineCreate(row)
    row.shown, row.tones = {}, {}
    striped(row)
    row.band = inset(fill(row, "BACKGROUND", 1, .077, .105, .166, .94), row, 0, 0, 0, 1)
    row.emblem = glyph(row, 15)
    row.emblem:SetPoint("LEFT", row, "LEFT", 6, 0)
    local point = W.ACCENT or TONES.gold
    row.accent = fill(row, "BACKGROUND", 2, point[1], point[2], point[3], .9)
    row.accent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    row.accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
    row.accent:SetWidth(2)
    row.left = text(row, nil)
    row.right = text(row, nil, "RIGHT")
    row.right:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.right:SetWidth(89)
    badge(row, row.right)
    row.meter = fill(row, "BACKGROUND", 1, .27, .83, .56, .18)
    row.meter:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.meter:SetHeight(15)
end

local function lineDraw(row, line, index)
    local score = line.key == "score"
    local section = line.head or score
    local icon = line.head and HEAD_ICON[line.key]
    if icon then art(row, "emblem", "Interface\\Icons\\" .. icon) end
    visible(row.emblem, icon)
    visible(row.band, section)
    visible(row.accent, section or line.source)
    visible(row.shade, not section and index % 2 == 0)
    goldMark(row, score and line.rightTone == "gold")
    local width = line.contribution
    visible(row.meter, width)
    if width and (row.meterSize ~= width or row.meterTone ~= line.rightTone) then
        row.meterSize, row.meterTone = width, line.rightTone
        local c = TONES[line.rightTone]
        row.meter:SetColorTexture(c[1], c[2], c[3], .18)
        row.meter:SetWidth(width)
    end
    put(row, "left", line.left or "")
    tone(row, "left", line.head and "gold" or line.tone or "plain")
    local right, rightTone = line.right, line.rightTone
    if line.map and mapFinder() then right, rightTone = ns.T("지도에서 찾기", "Find on map"), "gold" end
    put(row, "right", right or "")
    tone(row, "right", rightTone or "plain")
    local wide, offset = (right or "") == "", icon and 27 or 9
    if row.wide ~= wide or row.inset ~= offset then
        row.wide, row.inset = wide, offset
        row.left:ClearAllPoints()
        row.left:SetPoint("LEFT", row, "LEFT", offset, 0)
        row.left:SetPoint("RIGHT", row, "RIGHT", wide and -8 or -104, 0)
    end
end

local function lineEnter(row, line)
    if line.item then
        W.ItemTip(row, line.item, "ANCHOR_LEFT")
    elseif line.tip then
        W.Tip(row, line.title, line.tip, "ANCHOR_LEFT")
    end
end

function Window.DetailList(parent, win)
    W = ns.Widgets
    return W.List(parent, {
        rowHeight = LINE_ROW, window = win, select = false,
        key = function(line) return line.key end,
        create = lineCreate, draw = lineDraw,
        onClick = clickLine, onEnter = lineEnter,
        empty = { "추천할 아이템이 없습니다.", "No items to recommend." },
    })
end

function Window.Detail(row, st, class, spec, classView, optionKey)
    return detail(row, type(st) == "table" and st or nil, class, spec, classView and true or false, optionKey)
end

local function classEntries()
    local entries = { { value = false, text = { "내 캐릭터", "My character" } } }
    local list = ns.Rules.classList
    for i = 1, #list do
        if list[i] ~= ns.player.class then entries[#entries + 1] = { value = list[i], text = className(list[i]) } end
    end
    return entries
end

local function sizePanes(win)
    local compact = win.frame:GetHeight() < 360
    if win.compact == compact then return end
    win.compact = compact
    win.cands.frame:SetPoint("BOTTOMRIGHT", win.mid, "BOTTOMRIGHT", -3, compact and 3 or 37)
    visible(win.hint, not compact)
    visible(win.hintBar, not compact)
end

local function headers(win)
    local strip = paneBand(win.left, 27)
    win.groupTitle = text(win.left, "GameFontNormalSmall")
    win.groupTitle:SetPoint("LEFT", strip, "LEFT", 8, 0)
    win.groupTitle:SetWidth(159)
    win.groupCount = text(win.left, nil, "RIGHT")
    win.groupCount:SetPoint("RIGHT", strip, "RIGHT", -10, 0)
    win.groupCount:SetWidth(53)
    win.groupCount:SetTextColor(.62, .82, .98)
    win.hintBar = fill(win.mid, "BACKGROUND", 2, .063, .09, .14, .94)
    win.hintBar:SetPoint("BOTTOMLEFT", win.mid, "BOTTOMLEFT", 2, 2)
    win.hintBar:SetPoint("BOTTOMRIGHT", win.mid, "BOTTOMRIGHT", -2, 2)
    win.hintBar:SetHeight(33)
    local top = paneBand(win.right, 50)
    win.gem = glyph(win.right, 24)
    win.gem:SetPoint("RIGHT", top, "RIGHT", -10, 0)
    win.gem:SetAlpha(.55)
    win.ghost = glyph(win.mid, 118)
    win.ghost:SetPoint("BOTTOM", win.mid, "BOTTOM", 0, 62)
    win.ghost:SetAlpha(.085)
    win.ghost:SetDesaturated(true)
end

local function syncHeaders(win, groups, chosen, classView, count, items)
    local group = chosen and ns.Rules.Group(chosen)
    local label = group and ns.T(group.ko, group.en) or ""
    put(win, "groupTitle", classView and className(ns.viewClass) or ns.T("지금 장비", "Current gear"))
    put(win, "groupCount", tostring(#groups))
    local icon = slotArt(chosen)
    art(win, "gem", icon)
    art(win, "ghost", icon)

    visible(win.ghost, count > 0 and #items * ITEM_ROW + 194 <= win.mid:GetHeight())
    local owned, targets = 0, 0
    for _, item in ipairs(items) do
        if not item.header then
            if not classView and (item.worn or item.owned) then owned = owned + 1
            else targets = targets + 1 end
        end
    end
    win.cands.slotName, win.cands.ownedCount, win.cands.targetCount = label, owned, targets
end

local function build(win, frame, body)
    W = ns.Widgets
    win.shown, win.tones, win.optionKeys = {}, {}, {}

    win.who = text(body, "GameFontNormal")
    win.portrait = glyph(body, 20)
    win.portrait:SetPoint("TOPLEFT", body, "TOPLEFT", 3, 0)
    frameIcon(body, win.portrait, true)
    win.who:SetPoint("TOPLEFT", body, "TOPLEFT", 32, -4)
    win.who:SetWidth(252)
    win.classMenu = W.Menu(body, {
        width = 138, items = classEntries,
        get = function() return ns.viewClass or false end,
        set = function(value) pickClass(value or nil) end,
        title = { "다른 직업 보기", "Other class preview" },
        tip = { "다른 직업의 추천 장비를 봅니다. 이때는 내 장비와 비교하지 않는 보기 전용입니다. '내 캐릭터'를 고르면 돌아갑니다.",
            "View recommended gear for another class. This is view-only and is not compared with your equipment. "
            .. "Choose 'My character' to go back." },
    })
    win.classMenu:SetPoint("TOPLEFT", body, "TOPLEFT", 288, 0)

    local buttons = {
        { "settings", { "설정", "Settings" }, function() openOther("Options", "Toggle") end },
        { "search", { "아이템 검색", "Item search" }, function() openOther("Search", "Toggle") end },
        { "tryOn", { "BiS 착용", "Try on BiS" }, function() openOther("TryOn", "Toggle") end,
            { "캐릭터에 BiS를 입혀 보고 바뀌는 능력치를 봅니다.", "Try the BiS on your character and see the stat changes." } },
        { "criteria", { "BiS 기준", "BiS criteria" }, function() openOther("Criteria", "Toggle") end,
            { "점수와 BiS를 어떻게 정하는지 봅니다.", "Shows how the score and BiS are worked out." } },
        { "equipBest", { "추천 착용", "Equip best" }, function()
            if ns.Recommend and ns.Recommend.EquipBest then ns.Recommend.EquipBest() end
        end, { "가방에 있는 귀속 장비 중 지금보다 점수가 높은 최고 장비를 한 번에 착용합니다. 거래 가능한 착용 시 귀속(착귀) 아이템은 실수로 귀속되지 않도록 안전하게 제외합니다.",
            "Equips the highest-scoring soulbound upgrades from your bags out of combat. Unbound BoE items are safely skipped." }, "gold" },
        { "filters", { "필터", "Filters" }, function() openOther("Options", "Open", "filters") end,
            { "요구 레벨, 정렬, 획득처 등 추천 조건을 설정합니다.",
                "Set the required level, sorting, item sources and other recommendation filters." }, "gold" },
    }
    local x = 0
    for i = 1, #buttons do
        local spec = buttons[i]
        local button = W.Button(body, { text = spec[2], width = 88, tone = spec[5], onClick = spec[3], tip = spec[4] })
        button:SetPoint("TOPRIGHT", body, "TOPRIGHT", -x, 0)
        win[spec[1]] = button
        x = x + 92
    end

    local specItems = {}
    for i = 1, MAX_SPECS do specItems[i] = { key = i, text = "" } end
    win.specs = W.Tabs(body, { items = specItems, tabWidth = 132, onSelect = pickSpec })
    win.specs.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -28)
    win.specShown = {}
    win.views = W.Tabs(body, {
        items = {
            { key = "now", text = { "지금 착용", "Wearable now" } },
            { key = "next", text = { "다음 5레벨", "Next 5 levels" } },
        },
        selected = state.mode, tabWidth = 110, onSelect = pickMode,
    })
    win.views.frame:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -28)

    win.note = text(body, "GameFontDisableSmall")
    win.note:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -58)
    win.note:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -58)

    local left = W.Panel(body)
    left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -TOP)
    left:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, FOOT)
    left:SetWidth(LEFT_W)
    local mid = W.Panel(body)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 0)
    mid:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 6, 0)
    mid:SetWidth(MID_W)
    local right = W.Panel(body)
    right:SetPoint("TOPLEFT", mid, "TOPRIGHT", 6, 0)
    right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, FOOT)
    win.left, win.mid, win.right = left, mid, right
    headers(win)

    win.groups = W.List(left, {
        rowHeight = GROUP_ROW, window = win,
        key = function(slot) return slot.group end,
        create = groupCreate, draw = groupDraw,
        onSelect = function(key) pickGroup(key) end,
    })
    win.groups.frame:SetPoint("TOPLEFT", left, "TOPLEFT", 3, -28)
    win.groups.frame:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, 3)

    win.hint = text(mid, "GameFontDisableSmall")
    win.hint:SetPoint("LEFT", win.hintBar, "LEFT", 6, 0)
    win.hint:SetPoint("RIGHT", win.hintBar, "RIGHT", -6, 0)
    win.hint:SetWordWrap(true)
    win.hint:SetMaxLines(2)
    win.cands = W.List(mid, {
        rowHeight = ITEM_ROW, window = win, select = false,
        create = candidateCreate, draw = candidateDraw, clear = candidateClear,
        onClick = clickCandidate,
        onSelect = function(key) pickItem(key) end,
        tooltip = function(item)
            if item.header then return nil end
            return item.link or item.id
        end,
        empty = "",
    })
    win.cands.frame:SetPoint("TOPLEFT", mid, "TOPLEFT", 3, -3)
    sizePanes(win)
    frame:HookScript("OnSizeChanged", function() sizePanes(win); win:Refresh() end)
    win.cands.none:SetWidth(MID_W - 40)
    win.cands.none:SetJustifyH("CENTER")

    win.pick = W.Item(right, { size = 34, width = 274, height = 43, font = "GameFontNormal", mouse = true })
    win.pick:SetPoint("TOPLEFT", right, "TOPLEFT", 11, -4)
    win.pick:SetPoint("TOPRIGHT", right, "TOPRIGHT", -43, -4)
    win.pick.name:SetWordWrap(true)
    win.pick.name:SetMaxLines(2)
    win.pick.trim = frameIcon(win.pick, win.pick.icon, true)
    local optionItems = {}
    for i = 1, MAX_OPTIONS do optionItems[i] = { key = i, text = "" } end
    win.slots = W.Tabs(right, { items = optionItems, tabWidth = 98, height = 22, onSelect = pickOption })
    win.slots.frame:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -54)
    win.slotShown = {}
    win.lines = Window.DetailList(right, win)
    win.lines.frame:SetPoint("TOPLEFT", right, "TOPLEFT", 3, -52)
    win.lines.frame:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -3, 3)
    win.linesTop = 52

    win.status = text(body, "GameFontDisableSmall")
    win.status:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    win.status:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -18, 0)
end

local function syncTop(win, class, spec)
    local player = ns.player
    art(win, "portrait", "Interface\\Icons\\" .. (CLASS_ART[class] or "INV_Misc_QuestionMark"))
    local who = className(class) .. " Lv." .. tostring(player.level or "?")
    if not ns.viewClass and player.display then who = player.display .. " · " .. who end
    put(win, "who", who)
    local viewed = (ns.viewClass or "") .. ":" .. ns.GetActiveLocale()
    if win.shown.viewed ~= viewed then
        win.shown.viewed = viewed
        win.classMenu:Sync()
    end

    local specs = ns.Score.Specs(class)
    for i = 1, MAX_SPECS do
        local button, entry = win.specs.buttons[i], specs[i]
        local name = entry and entry.name or nil
        if win.specShown[i] ~= name then
            win.specShown[i] = name
            W.SetText(button.text, name or "")
        end
        visible(button, name ~= nil)
    end
    win.specs:Select(spec, true)
    win.views:Select(state.mode, true)

    local others = { settings = "Options", search = "Search", tryOn = "TryOn", criteria = "Criteria", filters = "Options" }
    for name, module in pairs(others) do
        local on = type(ns[module]) == "table"
        if win.shown[name] ~= on then
            win.shown[name] = on
            W.Enable(win[name], on)
        end
    end
    if win.equipBest then
        local canEquip = (ns.viewClass == nil) and type(ns.Recommend) == "table"
        if win.shown.equipBest ~= canEquip then
            win.shown.equipBest = canEquip
            W.Enable(win.equipBest, canEquip)
        end
    end
end

local function syncSlots(win, options, option)
    local many = options ~= nil and #options > 1
    local at
    for i = 1, MAX_OPTIONS do
        local button = win.slots.buttons[i]
        local entry = many and options[i] or nil
        local label = entry and entry.label or nil
        win.optionKeys[i] = entry and entry.key or nil
        if win.slotShown[i] ~= label then
            win.slotShown[i] = label
            W.SetText(button.text, label or "")
        end
        visible(button, label ~= nil)
        if entry and entry == option then at = i end
    end
    visible(win.slots.frame, many)
    if at then win.slots:Select(at, true) end
    local top = many and 79 or 52
    if win.linesTop ~= top then
        win.linesTop = top
        win.lines.frame:SetPoint("TOPLEFT", win.right, "TOPLEFT", 3, -top)
    end
end

local function emptyWords(win, key, ko, en)
    if win.shown.empty == key then return end
    win.shown.empty = key
    W.SetText(win.cands.none, ko, en)
end

local function statusWords(st, hidden)
    local parts = {}
    local options = ns.Options
    if type(options) == "table" and type(options.Range) == "function" then
        local lowest, highest, automatic = options.Range()
        local words = ns.F("요구 레벨 범위: %d ~ %d", "Required level range: %d ~ %d", lowest, highest)
        if automatic then words = words .. " (" .. ns.T("자동(현재-10)", "Auto (Lv-10)") .. ")" end
        parts[#parts + 1] = words
    end
    local pending = Core.Num(st.pending) or 0
    if pending > 0 then parts[#parts + 1] = ns.F("%d개 불러오는 중...", "Loading %d items...", pending) end
    if hidden > 0 then parts[#parts + 1] = ns.F("업그레이드가 아닌 %d개 숨김", "%d that are no upgrade hidden", hidden) end
    parts[#parts + 1] = ns.T("점수는 직업·역할별 스탯 가중치로 계산한 추정치입니다.", "Scores are estimates from per-class/role stat weights.")
    return table.concat(parts, " · ")
end

local function refresh(win)
    local spec, class = viewSpec()
    local classView = ns.viewClass ~= nil
    syncTop(win, class, spec)

    local groups = groupEntries(spec)
    local chosen
    for i = 1, #groups do
        if groups[i].group == state.group then chosen = state.group end
    end
    if not chosen and groups[1] then
        chosen = groups[1].group
        state.group, state.want = chosen, true
    end
    win.groups:SetItems(groups)
    win.groups:Select(chosen, true)

    local want = ranking("Want")
    local view = state.mode == "next" and "next" or "now"
    if state.want then
        state.want, state.asked = false, true
        if want then Core.Call(want, spec, chosen, view) end
    end
    local rows, st = groupRows(spec, chosen)
    if st.complete or st.building then
        state.asked = false
    elseif not state.asked then
        state.asked = true
        if want then Core.Call(want, spec, chosen, view) end
    end

    local items, count, hidden = candidates(rows, classView)
    local list = win.cands
    syncHeaders(win, groups, chosen, classView, count, items)
    list.state, list.classView = st, classView
    list:SetItems(items)
    local pick = chosen and state.picks[chosen] or nil
    local row = find(items, pick)
    if not row then
        pick = firstChoice(items)
        row = find(items, pick)
        if chosen then state.picks[chosen] = pick end
    end
    list:Select(pick, true)
    local stale = st.stale and true or false
    if win.shown.stale ~= stale then
        win.shown.stale = stale
        list.frame:SetAlpha(stale and 0.5 or 1)
    end
    if count > 0 then
        emptyWords(win, "none", nil)
    elseif not rows or (not st.complete and #rows == 0) then
        emptyWords(win, "wait", "아이템 정보를 불러오는 중입니다...", "Loading item info...")
    elseif hidden > 0 then
        emptyWords(win, "upgrades", "현재 조건에서 업그레이드할 아이템이 없습니다.\n('업그레이드만' 체크를 풀거나 요구 레벨 범위를 넓혀보세요)",
            "No upgrades found with the current filters.\n(Uncheck 'Upgrades only' or widen the level range)")
    else
        emptyWords(win, "nothing", "추천할 아이템이 없습니다.", "No items to recommend.")
    end
    local hint = ns.T("Shift+클릭: 채팅창에 링크 / Ctrl+클릭: 미리보기", "Shift+click: link in chat / Ctrl+click: preview")
    if mapFinder() then hint = ns.T("우클릭: 지도에서 획득처 찾기", "Right-click: find source on map") .. " · " .. hint end
    put(win, "hint", hint)

    local lines, result, option
    if row then
        lines, result, option = detail(row, st, class, spec, classView, state.options[row.id])
    else
        lines = {}
    end
    visible(win.pick, row ~= nil)
    win.detailId = row and row.id or nil
    local shownAs = row and (row.link or row.id) or nil
    if win.shown.pick ~= shownAs then
        win.shown.pick = shownAs
        win.pick:SetItem(row and row.id or nil, row and row.link or nil)
    end
    syncSlots(win, result and result.options or nil, option)
    win.lines:SetItems(lines)

    local note
    if classView then
        note = ns.T("다른 직업 보기: 지금 장비와 비교하지 않습니다.", "Other class preview: not compared with your gear.")
            .. " " .. ns.T("다른 직업 보기: 적중·전투력은 레벨 평균으로 계산합니다.", "Other class preview: hit and power use level averages.")
    elseif stale then
        note = ns.T("이전 결과입니다. 새로 계산하는 중…", "An earlier result. Working on the new one…")
    elseif result and result.outfitLoading then
        note = ns.T("착용 장비 확인 중", "Loading equipped gear")
    elseif not st.complete then
        note = ns.T("순위 확인 중", "Checking rank")
    else
        local top = ns.Recommend and ns.Recommend.TopUpgrades and ns.Recommend.TopUpgrades(2, spec) or nil
        if top and top[1] then
            local parts = {}
            for i = 1, #top do
                local t = top[i]
                local tag = t.owned and ns.T("[보유] ", "[Owned] ") or ""
                local src = (t.source and t.source ~= "") and (" · " .. t.source) or ""
                parts[#parts + 1] = format("%s: %s%s (%+.1f%s)", t.groupName, tag, t.name or ("#" .. t.id), t.gain, src)
            end
            note = ns.T("우선 추천 업그레이드 — ", "Top upgrades — ") .. table.concat(parts, "   |   ")
        else
            note = ns.T("BiS: 현재 요구 레벨·획득처 조건에서 부위별 1위", "BiS: first in each slot for the current level and source filters")
        end
    end
    put(win, "note", note)
    put(win, "status", statusWords(st, hidden))
end

local function notice(win, topic, a)
    if topic == "ranking" then
        if a ~= nil and a ~= (viewSpec()) then return false end
    elseif topic == "item" then
        return a ~= nil and a == win.detailId
    elseif topic == "sources" then
        return a == nil or a == win.detailId
    elseif topic == "spec" then
        if not ns.viewClass and not state.pinned then
            state.want = true
            Core.Tell("view", Window.View())
        end
    elseif topic == "class-view" then
        state.classSpec, state.picks, state.options, state.want = 1, {}, {}, true
        Core.Tell("view", Window.View())
    end
    return true
end

local function describe()
    if window then return window end
    W = ns.Widgets
    window = W.Window({
        name = NAME, title = TITLE, width = WIDTH, height = HEIGHT, strata = "HIGH",
        posKey = "point", alphaKey = "mainAlpha",
        resize = { heightKey = "height", minW = WIDTH, maxW = WIDTH, minH = MIN_HEIGHT, maxH = MAX_HEIGHT },
        topics = TOPICS, notice = notice, build = build, refresh = refresh,
        onShow = function()
            state.want, state.asked = true, false
            ns.Stats.Watch("window", true)

            if not state.greeted then
                state.greeted = true
                if ns.db and not ns.db.bisInfoHidden then openOther("Criteria", "Open", true) end
            end
        end,
        onHide = function(win)
            ns.Stats.Watch("window", false)
            state.asked = false
            if win.pick then
                win.shown.pick = nil
                win.pick:SetItem(nil)
            end
            win.detailId = nil
            if win.cands then win.cands.state = nil end
            openOther("Criteria", "Close", true)
        end,
    })
    return window
end

function Window.IsOpen()
    return window ~= nil and window:IsOpen()
end

function Window.Open(group, item)
    if type(group) == "string" and ns.Rules.Group(group) then
        if group ~= state.group then state.group, state.want = group, true end
        if type(item) == "number" then state.picks[group] = item end
    end
    local win = describe()
    local frame = win:Open()
    if group then win:Refresh() end
    return frame
end

function Window.Close()
    if window then window:Close() end
end

function Window.Toggle()
    if Window.IsOpen() then
        Window.Close()
        return false
    end
    Window.Open()
    return true
end
