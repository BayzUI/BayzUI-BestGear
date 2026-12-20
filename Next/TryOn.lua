local ADDON, ns = ...

local type, pairs, tostring, tonumber, pcall = type, pairs, tostring, tonumber, pcall
local floor, min = math.floor, math.min
local format, match, sort, concat = string.format, string.match, table.sort, table.concat

local Core = ns.Core

local TryOn = {}
ns.TryOn = TryOn

local W

local NAME = "BayzUIBestGearTryOn"
local WIDTH, HEIGHT = 790, 592
local MODEL_W, SLOTS_W = 250, 290
local SLOT_ROW, LINE_ROW = 24, 17
local MENU_ROWS = 14
local MAX_SPECS = 4
local NAME_ROUNDS = 20
local JOB = "tryon-sets"
local TOPICS = { "ranking", "outfit", "item", "spec", "level", "filters", "sources", "tryon-sets" }
local NONE = {}

local SLOT_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local SLOT_NAMES = {
    [1] = { "머리", "Head" }, [2] = { "목걸이", "Neck" }, [3] = { "어깨", "Shoulders" }, [15] = { "등", "Back" },
    [5] = { "가슴", "Chest" }, [9] = { "손목", "Wrists" }, [10] = { "손", "Hands" }, [6] = { "허리", "Waist" },
    [7] = { "다리", "Legs" }, [8] = { "발", "Feet" }, [11] = { "반지 1", "Ring 1" }, [12] = { "반지 2", "Ring 2" },
    [13] = { "장신구 1", "Trinket 1" }, [14] = { "장신구 2", "Trinket 2" }, [16] = { "주무기", "Main hand" },
    [17] = { "보조 장비", "Off-hand / Shield" }, [18] = { "원거리/성물", "Ranged / Relic" },
}
local HANDS = { [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT" }
local TONES = {
    plain = { 1, 1, 1 }, dim = { 0.62, 0.62, 0.62 }, good = { 0.35, 0.9, 0.4 }, bad = { 1, 0.42, 0.36 },
    gold = { 1, 0.827, 0.373 }, warn = { 1, 0.7, 0.3 },
}

local window
local state = {
    spec = nil,
    chosen = {},
    auto = true,
    queue = nil,
    recommended = true,
    menu = false,
}
local sets = { key = nil, list = nil }

local function put(row, name, words)
    if row.shown[name] == words then return end
    row.shown[name] = words
    row[name]:SetText(words or "")
end

local function tone(row, name, key)
    if row.tones[name] == key then return end
    row.tones[name] = key
    local c = TONES[key] or TONES.plain
    row[name]:SetTextColor(c[1], c[2], c[3])
end

local function label(parent, font, justify)
    local region = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    region:SetJustifyH(justify or "LEFT")
    region:SetWordWrap(false)
    return region
end

local function ranking(name)
    local module = ns.Ranking
    local fn = type(module) == "table" and module[name] or nil
    if type(fn) == "function" then return fn end
    return nil
end

local function specIndex()
    local list = ns.Rules.specs[ns.player.class]
    local count = list and #list or 0
    local index = state.spec
    if not index then index = ns.db and Core.Num(ns.db.previewSpec) or (ns.Score.Active()) end
    if type(index) ~= "number" or index < 1 or index > count then index = 1 end
    return index
end

local function groupsOfSlot(slot)
    local out, groups = {}, ns.Rules.groups
    for i = 1, #groups do
        local slots = groups[i].slots
        for j = 1, #slots do
            if slots[j] == slot then out[#out + 1] = groups[i] end
        end
    end
    return out
end

local function recOf(pick)
    return (ns.Stats.Item(pick.link or pick.id, 1))
end

local function pickOf(item)
    if type(item) == "number" then return { id = item } end
    if type(item) ~= "string" then return nil end
    local id = tonumber(match(item, "item:(%d+)"))
    if not id then return nil end
    return { id = id, link = item }
end

local function tried()
    local worn = ns.Outfit.Worn()
    local items, loading = {}, false
    for slot, rec in pairs(worn.items) do items[slot] = rec end
    for slot, pick in pairs(state.chosen) do
        if pick == NONE then
            items[slot] = nil
        else
            local rec = recOf(pick)
            if rec then items[slot] = rec else loading = true end
        end
    end
    return items, worn, loading
end

local function assign(slot, pick)
    local rec = recOf(pick)
    if not rec then
        if not slot then return false end
        state.chosen[slot] = pick
        return true
    end
    local player = ns.player
    local list = ns.Outfit.Placements(ns.Outfit.Make((tried())), rec, player.class, player.level)
    local placement
    for i = 1, #list do
        local found = list[i]
        if found.blocked ~= "class" and found.blocked ~= "unique" then
            if slot and found.slot == slot then
                placement = found
                break
            end
            if not slot and not placement then placement = found end
        end
    end
    if not placement then return false end
    local chosen = state.chosen
    chosen[placement.slot] = pick
    for i = 1, #placement.clear do chosen[placement.clear[i]] = NONE end

    if placement.slot == 16 and #placement.clear == 0 and chosen[17] == NONE then chosen[17] = nil end
    if placement.slot == 17 and #placement.clear == 0 and chosen[16] == NONE then chosen[16] = nil end
    return true
end

local function worth(spec, items)
    local player = ns.player
    local profile = ns.Score.Profile(player.class, spec, player.level)
    if not profile then return nil end
    local totals = ns.Outfit.Totals(ns.Outfit.Make(items))
    return (ns.Score.Points(profile, totals, ns.Score.Base(profile))), totals, profile
end

local function topRows(spec, groupKey, count)
    local get = ranking("Get")
    if not get then return nil end
    local ok, rows, st = Core.Call(get, spec, groupKey, "now")
    if not ok or type(rows) ~= "table" or type(st) ~= "table" or not st.complete then return nil end
    local out = {}
    for i = 1, #rows do
        local row = rows[i]
        if not row.future and not row.blocked and row.ready ~= false then
            out[#out + 1] = row
            if #out >= count then break end
        end
    end
    return out
end

local function gainIn(spec, row, slot)
    local ok, result = Core.Call(ns.Compare.Item, row.link or row.id, { spec = spec, level = ns.player.level })
    if not ok or type(result) ~= "table" then return nil end
    local options = result.options or {}
    for i = 1, #options do
        local option = options[i]
        if option.slot == slot and not option.blocked then return option.delta end
    end
    return nil
end

local function wearBest(spec)
    local chosen = {}
    state.chosen = chosen
    local worn = ns.Outfit.Worn()
    local groups = ns.Rules.groups
    for g = 1, #groups do
        local group = groups[g]
        local key, slots = group.key, group.slots
        if key ~= "MAIN1H" and key ~= "MAIN2H" and key ~= "OFF" then
            local rows = topRows(spec, key, #slots) or {}
            local free = {}
            for i = 1, #slots do free[slots[i]] = true end

            for i = 1, #rows do
                for j = 1, #slots do
                    if free[slots[j]] and worn.ids[slots[j]] == rows[i].id then
                        free[slots[j]], rows[i] = nil, false
                        break
                    end
                end
            end

            for i = 1, #rows do
                local row = rows[i]
                if row and row.upgrade then
                    local slot, most
                    if #slots == 1 then
                        slot = free[slots[1]] and slots[1] or nil
                    else
                        for j = 1, #slots do
                            local gain = free[slots[j]] and gainIn(spec, row, slots[j]) or nil
                            if gain and gain > 0 and (not most or gain > most) then slot, most = slots[j], gain end
                        end
                    end
                    if slot then
                        free[slot] = nil
                        chosen[slot] = { id = row.id, link = row.link }
                    end
                end
            end
        end
    end

    local two, one, off = topRows(spec, "MAIN2H", 1), topRows(spec, "MAIN1H", 1), topRows(spec, "OFF", 1)
    two, one, off = two and two[1] or nil, one and one[1] or nil, off and off[1] or nil
    local function try(main, second, empty)
        local before = { chosen[16], chosen[17] }
        if main and worn.ids[16] ~= main.id then chosen[16] = { id = main.id, link = main.link } end
        if empty then
            chosen[17] = NONE
        elseif second and worn.ids[17] ~= second.id then
            chosen[17] = { id = second.id, link = second.link }
        end
        local points = worth(spec, (tried()))
        local after = { chosen[16], chosen[17] }
        chosen[16], chosen[17] = before[1], before[2]
        return points, after
    end
    local best
    local bestPoints = worth(spec, (tried()))
    local function consider(main, second, empty)
        local points, picks = try(main, second, empty)
        if points and (not bestPoints or points > bestPoints) then best, bestPoints = picks, points end
    end
    local wornMain = worn.items[16]
    local twoHanded = wornMain ~= nil and wornMain.equipLoc == "INVTYPE_2HWEAPON"
    if two then consider(two, nil, true) end
    if one then consider(one, nil, false) end
    if off and not twoHanded then consider(nil, off, false) end
    if one and off then consider(one, off, false) end
    if best then chosen[16], chosen[17] = best[1], best[2] end
end

local function setsKey(spec, recommended)
    local player = ns.player
    return tostring(player.class) .. ":" .. tostring(player.level) .. ":" .. spec .. ":" .. tostring(recommended)
end

local function makeSets(job, spec, recommended, key)
    local data, rules = ns.SetData, ns.Rules.setSpecs or {}
    local player = ns.player
    local rule = ns.Rules.Spec(player.class, spec)
    local specKey = rule and rule.key or nil
    local Catalog, Sources = ns.Catalog, ns.Sources
    local list = {}
    if type(data) == "table" then
        for setID, record in pairs(data) do
            local variant = rules.variants and rules.variants[setID]
            local own = type(variant) == "table" and variant[specKey] or nil
            local meant = own ~= nil or (rules.recommended and rules.recommended[setID] == specKey)
            local pieces = own or (type(record) == "table" and record[3]) or nil
            if type(pieces) == "table" and (meant or not recommended) then
                local usable, unknown, ilvl, left = {}, 0, 0, 0
                for i = 1, #pieces do
                    local id = pieces[i]
                    local entry = Catalog.Get(id)
                    if entry and Catalog.Usable(entry, player.class, player.level) == true then
                        local hidden = Sources.Unknown(id)

                        if hidden or Sources.ItemAllowed(entry, id, player.level) or Sources.Owned(id) then
                            usable[#usable + 1] = id
                            if hidden then unknown = unknown + 1 end
                            if (entry.ilvl or 0) > ilvl then ilvl = entry.ilvl end
                        else
                            left = left + 1
                        end
                    end
                end
                if #usable > 0 then
                    list[#list + 1] = { setID = setID, ilvl = ilvl, pieces = usable, unknown = unknown, left = left,
                        first = usable[1], total = Core.Num(record[1]) or #pieces }
                end
            end
            job:Pause()
        end
    end
    sort(list, function(a, b)
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.setID < b.setID
    end)

    for i = 1, #list do
        local set = list[i]
        set.name = ns.Stats.SetName(set.setID)
            or ns.T("세트 #", "Set #") .. tostring(set.setID)
        job:Pause()
    end
    sets.key, sets.list = key, list
    Core.Tell("tryon-sets")
end

function TryOn.Sets(spec, recommended)
    spec = Core.Num(spec) or specIndex()
    recommended = recommended and true or false
    local key = setsKey(spec, recommended)
    if sets.key == key and sets.list then
        return sets.list
    end
    if sets.asked ~= key then
        sets.asked = key
        Core.Job(JOB, function(job) makeSets(job, spec, recommended, key) end)
    end
    return nil
end

local function wearSet(set)
    state.auto = false
    for i = 1, #set.pieces do assign(nil, { id = set.pieces[i] }) end
end

local function refreshNow()
    if window then window:RefreshNow() end
end

local function itemName(id, name)
    name = name or (_G.BayzUICatalogV1 and _G.BayzUICatalogV1.name(id))
    if name and name ~= "" then return name end
    return ns.T("정보 없음 #", "Unknown #") .. tostring(id)
end

local function setsLabel(win, waiting)
    local key = waiting and "wait" or "plain"
    if win.shown.sets == key then return end
    win.shown.sets = key
    if waiting then
        win.setsButton:SetLabel("세트 장비 불러오는 중", "Loading set items")
    else
        win.setsButton:SetLabel("세트 장비", "Item sets")
    end
end

local function openSetMenu(win)
    local spec = specIndex()
    local list = TryOn.Sets(spec, state.recommended)
    state.menu = list == nil
    setsLabel(win, state.menu)
    if not list then return end
    local rule = ns.Rules.Spec(ns.player.class, spec)
    local entries = { {
        key = "mode",
        text = state.recommended and ns.T("전체 착용 가능 세트 보기", "Show all wearable sets")
            or ns.F("%s 권장 세트만 보기", "Show only sets recommended for %s", rule and ns.T(rule.ko, rule.en) or ""),
        pick = function()
            state.recommended = not state.recommended
            openSetMenu(win)
        end,
    } }
    for i = 1, #list do
        local set = list[i]
        local words = (set.name or ns.T("불러오는 중…", "Loading…")) .. " (" .. #set.pieces .. "/" .. set.total .. ")"
        if set.unknown > 0 then words = words .. " · " .. ns.T("획득처 미확인", "Source unconfirmed") end

        if (set.left or 0) > 0 then
            words = words .. " · " .. ns.F("획득처 조건 제외 %d", "%d left out by source filters", set.left)
        end
        entries[#entries + 1] = { key = "set:" .. tostring(set.setID), text = words, pick = function()
            wearSet(set)
            refreshNow()
        end }
    end
    if #list == 0 then
        entries[#entries + 1] = { key = "none", disabled = true,
            text = state.recommended and ns.T("현재 조건에 맞는 권장 세트가 없습니다.", "No recommended sets match the current filters.")
                or ns.T("착용할 수 있는 세트가 없습니다.", "No wearable sets") }
    end
    W.OpenMenu(win.setsButton, entries, nil, { width = 320, maxRows = MENU_ROWS })
end

local function openSlotMenu(row, item)
    local spec, slot = specIndex(), item.slot
    local entries = { { key = "worn", text = ns.T("지금 장비", "Current gear"), pick = function()
        state.auto, state.chosen[slot] = false, nil
        refreshNow()
    end } }
    local get = ranking("Get")
    local groups = groupsOfSlot(slot)
    for g = 1, #groups do
        local group = groups[g]
        local rows, st
        if get then
            local ok
            ok, rows, st = Core.Call(get, spec, group.key, "now")
            if not ok then rows = nil end
        end
        if type(rows) == "table" and #rows > 0 then
            if #groups > 1 then
                entries[#entries + 1] = { key = "#" .. group.key, text = ns.T(group.ko, group.en), disabled = true }
            end
            local complete = type(st) == "table" and st.complete
            for i = 1, min(#rows, MENU_ROWS) do
                local candidate = rows[i]
                local words = itemName(candidate.id, candidate.name)
                local rank = complete and Core.Num(candidate.rank) or nil
                if rank then words = ns.F("%d위", "#%d", rank) .. "  " .. words end
                entries[#entries + 1] = { key = group.key .. ":" .. tostring(candidate.id), text = words, pick = function()
                    state.auto = false
                    assign(slot, { id = candidate.id, link = candidate.link })
                    refreshNow()
                end }
            end
        end
    end
    W.OpenMenu(row, entries, nil, { width = 300, maxRows = MENU_ROWS })
end

local function turn(self)
    local x = GetCursorPosition()
    local scale = self:GetEffectiveScale()
    if not (x and scale and scale > 0 and self.dragX) then return end
    self:SetFacing(self.dragFacing + (x / scale - self.dragX) * 0.01)
end

local function makeModel(parent)
    local ok, model = pcall(CreateFrame, "DressUpModel", nil, parent)
    if not ok or type(model) ~= "table" then return nil end
    model:SetAllPoints(parent)
    model:EnableMouse(true)

    model:SetScript("OnMouseDown", function(self, mouseButton)
        if mouseButton ~= "LeftButton" then return end
        local x = GetCursorPosition()
        local scale = self:GetEffectiveScale()
        if not (x and scale and scale > 0) then return end
        self.dragX, self.dragFacing = x / scale, self:GetFacing() or 0
        self:SetScript("OnUpdate", turn)
    end)
    model:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    model:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    return model
end

local function dress(win)
    local model = win.model
    if not model then return end
    local chosen, parts = state.chosen, {}
    for i = 1, #SLOT_ORDER do
        local slot = SLOT_ORDER[i]
        local pick = chosen[slot]
        if pick == NONE then
            parts[#parts + 1] = slot .. ":-"
        elseif pick then
            parts[#parts + 1] = slot .. ":" .. tostring(pick.link or pick.id)
        end
    end
    local signature = ns.Outfit.Worn().gen .. "|" .. concat(parts, ",")
    if win.dressed == signature then return end
    win.dressed = signature
    pcall(model.SetUnit, model, "player")
    pcall(model.Dress, model)
    local undress = model.UndressSlot
    for i = 1, #SLOT_ORDER do
        local slot = SLOT_ORDER[i]
        local pick = chosen[slot]
        if pick == NONE then
            if type(undress) == "function" then pcall(undress, model, slot) end
        elseif pick then
            pcall(model.TryOn, model, pick.link or ("item:" .. pick.id), HANDS[slot])
        end
    end
end

local function amount(n)
    if n == floor(n) then return format("%+d", ns.Text.Whole(n)) end
    return format("%+.1f", n)
end

local function changes(spec)
    local lines, n = {}, 0
    local function add(line)
        n = n + 1
        lines[n] = line
    end
    local items, worn, loading = tried()
    local after, totals, profile = worth(spec, items)
    if not after then return lines end
    local before = ns.Outfit.Totals(worn)
    local now = ns.Score.Points(profile, before, ns.Score.Base(profile))
    local moved = after - now
    add({ key = "score", left = ns.F("점수 %+.1f", "Score %+.1f", moved),
        tone = moved > 0 and "good" or (moved < 0 and "bad" or "plain") })
    if loading or before.loading then
        add({ key = "wait", left = ns.T("아이템 정보를 불러오는 중입니다...", "Loading item info..."), tone = "dim" })
    end
    local keys, any = ns.Stats.Keys, false
    for i = 1, #keys do
        local key = keys[i].key
        local delta = (totals.stats[key] or 0) - (before.stats[key] or 0)
        if delta ~= 0 then
            any = true
            add({ key = "s:" .. key, left = ns.Stats.Label(key) or key, right = amount(delta), rightTone = delta > 0 and "good" or "bad" })
        end
    end
    local hands = { { "dpsMain", "main" }, { "dpsOff", "off" }, { "dpsRanged", "ranged" } }
    for i = 1, #hands do
        local delta = (totals.dps[hands[i][2]] or 0) - (before.dps[hands[i][2]] or 0)
        if delta ~= 0 then
            any = true
            add({ key = "s:" .. hands[i][1], left = ns.Stats.Label(hands[i][1]) or hands[i][1], right = amount(delta),
                rightTone = delta > 0 and "good" or "bad" })
        end
    end
    if not any then add({ key = "same", left = ns.T("바뀌는 능력치가 없습니다.", "No stats change."), tone = "dim" }) end
    local bonuses = ns.Outfit.SetChanges(before, totals)
    for i = 1, #bonuses do
        local bonus = bonuses[i]
        local on = (tonumber(bonus.change) or 0) > 0
        local words = (on and "+ " or "- ") .. (bonus.name or ns.T("불러오는 중…", "Loading…")) .. " (" .. tostring(bonus.count or "?") .. ")"
        if bonus.effect and bonus.effect ~= "" then words = words .. ": " .. bonus.effect end
        add({ key = "set:" .. tostring(bonus.setID) .. ":" .. tostring(bonus.count), left = words, tip = bonus.effect,
            title = bonus.name, tone = on and "good" or "bad" })
    end
    return lines
end

local function placeQueue()
    local queue = state.queue
    if not queue then return end
    local left
    for i = 1, #queue do
        local pick = queue[i]
        if recOf(pick) then
            assign(nil, pick)
        else
            left = left or {}
            left[#left + 1] = pick
        end
    end
    state.queue = left
end

local function slotItems()
    local out, chosen = {}, state.chosen
    local worn = ns.Outfit.Worn()
    for i = 1, #SLOT_ORDER do
        local slot = SLOT_ORDER[i]
        local pick = chosen[slot]
        local item = { key = slot, slot = slot }
        if pick == NONE then
            item.empty, item.picked = true, true
        elseif pick then
            item.id, item.link, item.picked = pick.id, pick.link, true
        else
            local rec = worn.items[slot]
            item.id, item.link = rec and rec.id or worn.ids[slot], rec and rec.link or nil
            item.empty = item.id == nil
        end
        out[i] = item
    end
    return out
end

local function slotCreate(row)
    row.shown, row.tones = {}, {}
    row.name = label(row, "GameFontNormalSmall")
    row.name:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.name:SetWidth(78)
    row.cell = W.Item(row, { size = 18, width = 150, height = 20 })
    row.cell:SetPoint("LEFT", row, "LEFT", 84, 0)
    row.tag = label(row, "GameFontDisableSmall", "RIGHT")
    row.tag:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.tag:SetWidth(46)
    row.cell:SetPoint("RIGHT", row.tag, "LEFT", -2, 0)
end

local function slotDraw(row, item)
    local names = SLOT_NAMES[item.slot]
    put(row, "name", names and ns.T(names[1], names[2]) or tostring(item.slot))
    local shownAs = item.link or item.id
    if row.shown.cell ~= shownAs then
        row.shown.cell = shownAs
        row.cell:SetItem(item.id, item.link)
    end
    local words, key = "", "dim"
    if item.empty then
        words = ns.T("빈 슬롯", "Empty slot")
    elseif not item.picked then
        words = ns.T("착용", "Worn")
    elseif ns.Sources.Unknown(item.id) then
        words, key = "?", "warn"
    end
    put(row, "tag", words)
    tone(row, "tag", key)
end

local function lineCreate(row)
    row.shown, row.tones = {}, {}
    row.left = label(row)
    row.left:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.left:SetPoint("RIGHT", row, "RIGHT", -54, 0)
    row.right = label(row, nil, "RIGHT")
    row.right:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.right:SetWidth(50)
end

local function lineDraw(row, line)
    put(row, "left", line.left or "")
    tone(row, "left", line.tone or "plain")
    put(row, "right", line.right or "")
    tone(row, "right", line.rightTone or "plain")
    local wide = line.right == nil
    if row.wide ~= wide then
        row.wide = wide
        row.left:SetPoint("RIGHT", row, "RIGHT", wide and -2 or -54, 0)
    end
end

local function pickSpec(index)
    state.spec = index
    if ns.db then ns.db.previewSpec = index end
    local want = ranking("Want")
    if want then Core.Call(want, index) end
    refreshNow()
end

local function build(win, _, body)
    W = ns.Widgets
    win.shown = {}
    local items = {}
    for i = 1, MAX_SPECS do items[i] = { key = i, text = "" } end
    win.specs = W.Tabs(body, { items = items, tabWidth = 124, onSelect = pickSpec })
    win.specs.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    win.specShown = {}
    win.setsButton = W.Button(body, { text = { "세트 장비", "Item sets" }, width = 190, height = 24, tone = "gold",
        onClick = function()
            if W.MenuOwner() == win.setsButton then
                W.CloseMenu()
            else
                openSetMenu(win)
            end
        end })
    win.setsButton:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)

    local stage = W.Panel(body)
    stage:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -32)
    stage:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 50)
    stage:SetWidth(MODEL_W)
    win.stage = stage
    win.model = makeModel(stage)
    local hint = W.Label(body, { "끌어서 돌리기", "Drag to turn" }, "GameFontDisableSmall")
    hint:SetPoint("TOP", stage, "BOTTOM", 0, -4)

    local middle = W.Panel(body)
    middle:SetPoint("TOPLEFT", stage, "TOPRIGHT", 8, 0)
    middle:SetPoint("BOTTOMLEFT", stage, "BOTTOMRIGHT", 8, 0)
    middle:SetWidth(SLOTS_W)
    win.slots = W.List(middle, {
        rowHeight = SLOT_ROW, window = win, select = false,
        key = function(item) return item.slot end,
        create = slotCreate, draw = slotDraw,
        clear = function(row)
            row.shown.cell = nil
            row.cell:SetItem(nil)
        end,
        onClick = function(item, mouseButton, row)
            if mouseButton == "RightButton" then
                if item.id and type(ns.OpenInMapFinder) == "function" then
                    Core.Call(ns.OpenInMapFinder, ns, item.id, { src = ns.Sources.Of(item.id) or {} }, item.link)
                end
                return
            end
            openSlotMenu(row, item)
        end,
        tooltip = function(item) return item.link or item.id end,
    })
    win.slots.frame:SetPoint("TOPLEFT", middle, "TOPLEFT", 3, -3)
    win.slots.frame:SetPoint("BOTTOMRIGHT", middle, "BOTTOMRIGHT", -3, 3)

    local side = W.Panel(body)
    side:SetPoint("TOPLEFT", middle, "TOPRIGHT", 8, 0)
    side:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 50)
    local title = W.Section(side, { "능력치 변화", "Stat changes" })
    title:SetPoint("TOPLEFT", side, "TOPLEFT", 6, -6)
    local sub = W.Label(side, { "지금 장비 → 고른 장비", "Current gear → chosen gear" }, "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    win.lines = W.List(side, {
        rowHeight = LINE_ROW, window = win, select = false,
        key = function(line) return line.key end,
        create = lineCreate, draw = lineDraw,
        onEnter = function(row, line)
            if line.tip then W.Tip(row, line.title, line.tip, "ANCHOR_LEFT") end
        end,
    })
    win.lines.frame:SetPoint("TOPLEFT", side, "TOPLEFT", 3, -40)
    win.lines.frame:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", -3, 3)

    win.best = W.Button(body, { text = { "모두 BiS", "All BiS" }, width = 88, height = 24, tone = "green",
        onClick = function()
            state.auto, state.queue = true, nil
            refreshNow()
        end })
    win.best:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    win.now = W.Button(body, { text = { "지금 장비", "Current gear" }, width = 88, height = 24,
        onClick = function()
            state.auto, state.chosen, state.queue = false, {}, nil
            refreshNow()
        end })
    win.now:SetPoint("LEFT", win.best, "RIGHT", 6, 0)
    win.equipOwned = W.Button(body, { text = { "보유 장비 착용", "Equip owned" }, width = 112, height = 24, tone = "gold",
        onClick = function()
            if Core.InCombat() then
                if _G.DEFAULT_CHAT_FRAME then
                    _G.DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r: "
                        .. ns.T("전투 중에는 장비를 교체할 수 없습니다.", "Cannot equip gear in combat."))
                end
                return
            end
            if ns.Recommend and type(ns.Recommend.EquipBest) == "function" then
                ns.Recommend.EquipBest()
            end
        end,
        tip = { "가방에 있는 귀속 업그레이드 장비를 전투 외 상태에서 착용합니다.",
            "Equips soulbound upgrades from your bags out of combat." } })
    win.equipOwned:SetPoint("LEFT", win.now, "RIGHT", 6, 0)
    win.wishMissing = W.Button(body, { text = { "미보유 BiS 위시 추가", "Wish missing BiS" }, width = 138, height = 24, tone = "blue",
        onClick = function()
            if not (ns.Compare and type(ns.Compare.SetWish) == "function") then return end
            local list = slotItems()
            local added = 0
            for i = 1, #list do
                local it = list[i]
                if it.picked and it.id then
                    local owned = ns.Outfit and ns.Outfit.Wears and ns.Outfit.Wears(it.id)
                    if not owned and C_Item and type(C_Item.GetItemCount) == "function" then
                        local ok, n = pcall(C_Item.GetItemCount, it.id, true)
                        if ok and type(n) == "number" and n > 0 then owned = true end
                    end
                    local already = ns.Compare.IsWish and ns.Compare.IsWish(it.id)
                    if not owned and not already then
                        ns.Compare.SetWish(it.id, true)
                        added = added + 1
                    end
                end
            end
            if _G.DEFAULT_CHAT_FRAME then
                _G.DEFAULT_CHAT_FRAME:AddMessage("|cffF1BD57BayzUI - Best Gear|r: "
                    .. (added > 0
                        and ns.F("미보유 BiS %d개를 위시리스트에 추가했습니다.", "Added %d unowned BiS item(s) to Wish List.", added)
                        or ns.T("추가할 미보유 BiS 장비가 없습니다.", "No new unowned BiS items to add.")))
            end
        end,
        tip = { "현재 미리보기에서 보유하지 않은 BiS 장비를 한 번에 위시리스트에 추가합니다.",
            "Adds all unowned previewed BiS items to your Wish List at once." } })
    win.wishMissing:SetPoint("LEFT", win.equipOwned, "RIGHT", 6, 0)
    win.note = label(body, "GameFontDisableSmall")
    win.note:SetPoint("LEFT", win.wishMissing, "RIGHT", 10, 0)
    win.note:SetPoint("RIGHT", body, "RIGHT", 0, 0)
end

local function refresh(win)
    local spec = specIndex()
    local specs = ns.Score.Specs(ns.player.class)
    for i = 1, MAX_SPECS do
        local button, name = win.specs.buttons[i], specs[i] and specs[i].name or nil
        if win.specShown[i] ~= name then
            win.specShown[i] = name
            W.SetText(button.text, name or "")
        end
        if button:IsShown() ~= (name ~= nil) then button:SetShown(name ~= nil) end
    end
    win.specs:Select(spec, true)

    if state.auto then wearBest(spec) end
    placeQueue()
    win.slots:SetItems(slotItems())
    dress(win)
    win.lines:SetItems(changes(spec))

    if state.menu and TryOn.Sets(spec, state.recommended) then openSetMenu(win) end
    setsLabel(win, state.menu)
    local note = ns.T("클릭: 다른 순위 고르기", "Click: pick another place")
    if type(ns.OpenInMapFinder) == "function" then
        note = note .. " · " .. ns.T("우클릭: 지도에서 획득처 찾기", "Right-click: find source on map")
    end
    if win.shown.note ~= note then
        win.shown.note = note
        win.note:SetText(note)
    end
end

local function notice(win, topic, a)
    if topic == "ranking" then
        return a == nil or a == specIndex()
    elseif topic == "item" then

        if a == nil then return true end
        for _, pick in pairs(state.chosen) do
            if pick ~= NONE and pick.id == a then return true end
        end
        local queue = state.queue
        for i = 1, queue and #queue or 0 do
            if queue[i].id == a then return true end
        end
        return false
    elseif topic == "spec" then
        return state.spec == nil
    elseif topic == "filters" then
        sets.key, sets.list, sets.asked = nil, nil, nil
    end
    return true
end

local function describe()
    if window then return window end
    W = ns.Widgets
    window = W.Window({
        name = NAME, title = { "BiS 착용 보기", "BiS try-on" }, width = WIDTH, height = HEIGHT, strata = "DIALOG",
        topics = TOPICS, notice = notice, build = build, refresh = refresh,
        onShow = function()
            ns.Stats.Watch("tryon", true)
            local want = ranking("Want")
            if want then Core.Call(want, specIndex()) end
        end,
        onHide = function(win)
            ns.Stats.Watch("tryon", false)
            Core.Cancel(JOB)
            sets.asked = nil
            state.chosen, state.queue, state.auto, state.menu = {}, nil, true, false
            win.dressed = nil
            if win.model then pcall(win.model.ClearModel, win.model) end
        end,
    })
    return window
end

function TryOn.IsOpen()
    return window ~= nil and window:IsOpen()
end

function TryOn.Open(items)
    local win = describe()
    if type(items) == "table" and #items > 0 then
        local queue = {}
        for i = 1, #items do
            local pick = pickOf(items[i])
            if pick then queue[#queue + 1] = pick end
        end
        state.auto, state.chosen, state.queue = false, {}, queue
        if win:IsOpen() then win:RefreshNow() end
    end
    return win:Open()
end

function TryOn.Close()
    if window then window:Close() end
end

function TryOn.Toggle()
    if TryOn.IsOpen() then
        TryOn.Close()
        return false
    end
    TryOn.Open()
    return true
end
