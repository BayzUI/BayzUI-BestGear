local ADDON, ns = ...
local L = ns.L

local BisPreview = {}
ns.BisPreview = BisPreview

local WIDTH, HEIGHT = 790, 592
local SLOT, GAP = 40, 6
local LEFT_X = 16
local MODEL_X, MODEL_W, MODEL_H = LEFT_X + SLOT + 10, 290, 372
local RIGHT_X = MODEL_X + MODEL_W + 10
local STATS_X = RIGHT_X + SLOT + 64
local TOP = -84
local NONE = "none"

local LEFT = {
    { inv = 1, group = "HEAD", slotName = "HeadSlot" }, { inv = 2, group = "NECK", slotName = "NeckSlot" },
    { inv = 3, group = "SHOULDER", slotName = "ShoulderSlot" }, { inv = 15, group = "CLOAK", slotName = "BackSlot" },
    { inv = 5, group = "CHEST", slotName = "ChestSlot" }, { inv = 9, group = "WRIST", slotName = "WristSlot" },
}
local RIGHT = {
    { inv = 10, group = "HAND", slotName = "HandsSlot" }, { inv = 6, group = "WAIST", slotName = "WaistSlot" },
    { inv = 7, group = "LEGS", slotName = "LegsSlot" }, { inv = 8, group = "FEET", slotName = "FeetSlot" },
    { inv = 11, group = "FINGER", slotName = "Finger0Slot" }, { inv = 12, group = "FINGER", slotName = "Finger1Slot" },
    { inv = 13, group = "TRINKET", slotName = "Trinket0Slot" }, { inv = 14, group = "TRINKET", slotName = "Trinket1Slot" },
}
local BOTTOM = {
    { inv = 16, group = "MAIN", slotName = "MainHandSlot" }, { inv = 17, group = "OFF", slotName = "SecondaryHandSlot" },
    { inv = 18, group = "RANGED", slotName = "RangedSlot" },
}
local ALL = {}
for _, list in ipairs({ LEFT, RIGHT, BOTTOM }) do for _, info in ipairs(list) do ALL[#ALL + 1] = info end end

local frame, model, menu, specTabs, statLines, noteText, scoreText, referenceButton, setButton
local slotButtons = {}
local state = { si = nil, sel = {}, custom = false }

local function groupByKey(key)
    for _, g in ipairs(ns.GROUPS or {}) do if g.key == key then return g end end
end

local function ranked(si, key)
    local lists = ns.rankedLists and ns.rankedLists[si]
    return lists and lists[key] or {}
end

local function referenceSpecs()
    return ns.ReferenceBiS and ns.ReferenceBiS[ns:GetActiveClassToken()] or {}
end

local function referenceName(spec)
    return (ns.GetActiveLocale() == "koKR" and spec[1] or spec[2])
end

local function currentReference()
    local ref = state.reference
    for _, spec in ipairs(referenceSpecs()) do
        if spec == ref then return ref end
    end
end

local function wornEntry(inv)
    if ns.viewClass then return nil end
    local link = GetInventoryItemLink("player", inv)
    if not link then return nil end
    local name, _, quality, ilvl = ns.GetItemInfoC(link)
    return { id = GetInventoryItemID("player", inv), link = link, quality = quality, ilvl = ilvl or 0, worn = true, name = name }
end

local function entryLoc(entry)
    if not entry or entry == NONE or not entry.link then return nil end
    local ok, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, entry.link)
    return ok and loc or nil
end

local itemEquipLimits = {}
local function equipmentLimit(entry)
    if not entry or entry == NONE or not entry.id then return end
    local id = entry.id
    local cached = itemEquipLimits[id]
    if cached ~= nil then return cached or nil end
    local function remember(key, maximum)
        local limit = { key = key, maximum = maximum }
        itemEquipLimits[id] = limit
        return limit
    end
    local function readable(value) return not issecretvalue or not issecretvalue(value) end
    local info = C_Item and C_Item.GetItemUniquenessByID
    if type(info) == "function" then
        local ok, unique, name, maximum, category = pcall(info, id)
        if ok and readable(unique) and readable(name) and readable(maximum) and readable(category) then
            if type(maximum) == "number" and maximum > 0 then
                local key = type(category) == "number" and category > 0 and category
                    or type(name) == "string" and name ~= "" and name or -id
                return remember(key, maximum)
            elseif unique == true then
                return remember(-id, 1)
            elseif unique == false then
                itemEquipLimits[id] = false
                return
            end
        end
    end
    local lookup = (C_Item and C_Item.GetItemUniqueness) or _G.GetItemUniqueness
    if type(lookup) == "function" then
        local ok, category, maximum = pcall(lookup, id)
        if ok and readable(category) and readable(maximum) and type(maximum) == "number" and maximum > 0 then
            return remember(type(category) == "number" and category > 0 and category or -id, maximum)
        end
    end

    local getTip = C_TooltipInfo and C_TooltipInfo.GetItemByID
    local pattern = ns.SetBonus and ns.SetBonus.PatternOf and ns.SetBonus.PatternOf(_G.ITEM_LIMIT_CATEGORY_MULTIPLE)
    if type(getTip) ~= "function" or (not pattern and not _G.ITEM_UNIQUE_EQUIPPABLE) then return end
    local ok, tip = pcall(getTip, id)
    if not ok or type(tip) ~= "table" or type(tip.lines) ~= "table" then return end
    local first = tip.lines[1] and tip.lines[1].leftText
    if not readable(first) or type(first) ~= "string" or first == "" or first == _G.RETRIEVING_ITEM_INFO then return end
    local complete = true
    for _, line in ipairs(tip.lines) do
        local text = line.leftText
        if not readable(text) then
            complete = false
        elseif type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if pattern then
                local name, maximum = text:match(pattern)
                maximum = tonumber(maximum)
                if name and maximum and maximum > 0 then return remember(name, maximum) end
            end
            if text == _G.ITEM_UNIQUE_EQUIPPABLE then return remember(-id, 1) end
        end
    end
    if complete then itemEquipLimits[id] = false end
end

local function acceptEquipmentLimit(used, entry)
    local limit = equipmentLimit(entry)
    if not limit then return true end
    local count = used[limit.key] or 0
    if count >= limit.maximum then return false end
    used[limit.key] = count + 1
    return true
end

local function enforceEquipmentLimits(sel, preferred)
    local used, picked = {}, {}
    for _, inv in ipairs(preferred or {}) do
        picked[inv] = true
        if not acceptEquipmentLimit(used, sel[inv]) then sel[inv] = NONE end
    end
    for _, info in ipairs(ALL) do
        if not picked[info.inv] and not acceptEquipmentLimit(used, sel[info.inv]) then sel[info.inv] = NONE end
    end
end

local function groupForSlot(info, entry)
    if info.group == "MAIN" then
        return groupByKey(entryLoc(entry) == "INVTYPE_2HWEAPON" and "MAIN2H" or "MAIN1H")
    end
    return groupByKey(info.group)
end

local function firstOther(list, ...)
    local skip = {}
    for i = 1, select("#", ...) do local id = select(i, ...); if id then skip[id] = true end end
    for _, entry in ipairs(list) do if not skip[entry.id] then return entry end end
end

function BisPreview.defaultSet(si)
    local sel = {}
    for _, info in ipairs(ALL) do
        if info.group ~= "MAIN" and info.group ~= "OFF" and info.group ~= "FINGER" and info.group ~= "TRINKET" then
            sel[info.inv] = ranked(si, info.group)[1] or wornEntry(info.inv)
        end
    end
    for _, pair in ipairs({ { "FINGER", 11, 12 }, { "TRINKET", 13, 14 } }) do
        local key, slotA, slotB = pair[1], pair[2], pair[3]
        local list = ranked(si, key)
        local best = { list[1], list[2] }
        local wornA, wornB = GetInventoryItemID("player", slotA), GetInventoryItemID("player", slotB)
        local free = {}
        for _, entry in ipairs(best) do
            if entry.id == wornA and not sel[slotA] then sel[slotA] = entry
            elseif entry.id == wornB and not sel[slotB] then sel[slotB] = entry
            else free[#free + 1] = entry end
        end
        for _, slot in ipairs({ slotA, slotB }) do
            if not sel[slot] then sel[slot] = table.remove(free, 1) or wornEntry(slot) end
        end
    end
    local twoHand = ranked(si, "MAIN2H")[1]
    local oneHand = ranked(si, "MAIN1H")[1]
    local wornMain = wornEntry(16)
    if entryLoc(wornMain) == "INVTYPE_2HWEAPON" then
        if not oneHand then twoHand = twoHand or wornMain end
    else
        oneHand = oneHand or wornMain
    end
    local offHand = firstOther(ranked(si, "OFF"), oneHand and oneHand.id)
    local pairScore = (oneHand and oneHand.score or 0) + (offHand and offHand.score or 0)
    if twoHand and (not oneHand or (twoHand.score or 0) >= pairScore) then
        sel[16], sel[17] = twoHand, NONE
    else
        sel[16] = oneHand
        sel[17] = offHand or wornEntry(17)
    end
    enforceEquipmentLimits(sel)
    return sel
end

function BisPreview.currentSet()
    local sel = {}
    for _, info in ipairs(ALL) do sel[info.inv] = wornEntry(info.inv) end
    if sel[16] and entryLoc(sel[16]) == "INVTYPE_2HWEAPON" and not sel[17] then sel[17] = NONE end
    return sel
end

local K = ns.StatWeights.KEYS
local CR = ns.StatWeights.CR

local STAT_ROWS = {
    { key = K.STR, label = "힘" }, { key = K.AGI, label = "민첩성" }, { key = K.STA, label = "체력" },
    { key = K.INT, label = "지능" }, { key = K.SPI, label = "정신력" },
    { key = K.AP, label = "전투력" }, { key = K.RAP, label = "원거리 전투력" }, { key = K.FAP, label = "야성 전투력" },
    { key = K.SP, label = "주문력" }, { key = K.HEAL, label = "치유량" }, { key = K.SDMG, label = "주문력" },
    { key = K.MP5, label = "5초당 마나 회복" },
    { key = K.HIT, label = "적중도", cr = CR.HIT_MELEE }, { key = K.CRIT, label = "치명타", cr = CR.CRIT_MELEE },
    { key = K.HASTE, label = "가속", cr = CR.HASTE_MELEE }, { key = K.EXP, label = "숙련도", cr = CR.EXPERTISE },
    { key = K.PIERCE, label = "주문 관통력" },
    { key = K.SHADOW, label = "암흑 주문력" }, { key = K.FIRE, label = "화염 주문력" }, { key = K.FROST, label = "냉기 주문력" },
    { key = K.ARCANE, label = "비전 주문력" }, { key = K.NATURE, label = "자연 주문력" }, { key = K.HOLY, label = "신성 주문력" },
    { key = K.DEF, label = "방어 숙련도" }, { key = K.DODGE, label = "회피", cr = CR.DODGE }, { key = K.PARRY, label = "무기 막기", cr = CR.PARRY },
    { key = K.BLOCKR, label = "방패 막기", cr = CR.BLOCK }, { key = K.BLOCKV, label = "방패 피해 방어량" },
    { key = K.ARMOR, label = "방어도" },
}

local function statLabel(row)
    return ns.StatWeights.Label(row.key, row.label)
end

local function statsOf(entry)
    if not entry or entry == NONE or not entry.link then return {} end
    local stats = ns.GetStats and ns.GetStats(entry.link)
    return type(stats) == "table" and stats or {}
end

function BisPreview.changes(si, sel)
    local spec = ns:GetSpecList()[si]
    local diff, score = {}, 0
    local dpsMain, dpsRanged = 0, 0
    local current = BisPreview.currentSet()
    for _, info in ipairs(ALL) do
        local new, old = sel[info.inv], current[info.inv]
        if new == NONE then new = nil end
        if old == NONE then old = nil end
        local same = (new and old and new.id == old.id) or (not new and not old)
        if not same then
            local newStats, oldStats = statsOf(new), statsOf(old)
            for key, amount in pairs(newStats) do
                if type(amount) == "number" then diff[key] = (diff[key] or 0) + amount end
            end
            for key, amount in pairs(oldStats) do
                if type(amount) == "number" then diff[key] = (diff[key] or 0) - amount end
            end
            if info.inv == 16 then dpsMain = (newStats[K.DPS] or 0) - (oldStats[K.DPS] or 0) end
            if info.inv == 18 then dpsRanged = (newStats[K.DPS] or 0) - (oldStats[K.DPS] or 0) end
            if spec then
                local engine = ns.GearScoringEngine
                local newScore = new and engine.evaluateItemRoleScore(new.link, new.ilvl, ns.StatWeights.For(si, spec, groupForSlot(info, new))) or 0
                local oldScore = old and engine.evaluateItemRoleScore(old.link, old.ilvl, ns.StatWeights.For(si, spec, groupForSlot(info, old))) or 0
                score = score + newScore - oldScore
            end
        end
    end
    return diff, dpsMain, dpsRanged, score
end

local function qualityColor(quality)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    if c then return c.r, c.g, c.b end
    return 0.6, 0.6, 0.6
end

local function emptyIcon(info)
    local ok, _, texture = pcall(GetInventorySlotInfo, info.slotName)
    if ok and texture then return texture end
    return "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end

local function tagFor(entry)
    if not entry or entry == NONE then return "" end
    if entry.provisional then return "|cff9baabd" .. L["순위 확인 중"] .. "|r" end
    if entry.worn and not entry.rank then return "|cff4bc8e8" .. L["착용"] .. "|r" end
    if entry.bis == 2 then return "|cffffcf68BiS|r" end
    if entry.rank then return "|cff9baabd" .. format(L["%d위"], entry.rank) .. "|r" end
    return ""
end

function BisPreview.refreshSlots()
    for _, info in ipairs(ALL) do
        local button = slotButtons[info.inv]
        local entry = state.sel[info.inv]
        if entry == NONE then
            button.icon:SetTexture(emptyIcon(info))
            button.icon:SetDesaturated(true)
            button:SetBackdropBorderColor(0.25, 0.3, 0.35, 1)
            button.tag:SetText("")
        elseif entry then
            local icon = entry.rec and entry.rec.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.id))
            button.icon:SetTexture(icon or emptyIcon(info))
            button.icon:SetDesaturated(false)
            button:SetBackdropBorderColor(qualityColor(entry.quality))

            local tag = tagFor(entry)
            local wornNow = GetInventoryItemID("player", info.inv) == entry.id
            if wornNow and entry.rank then tag = tag .. " |cff4bc8e8" .. L["착용"] .. "|r" end
            button.tag:SetText(tag)
        else
            button.icon:SetTexture(emptyIcon(info))
            button.icon:SetDesaturated(true)
            button:SetBackdropBorderColor(0.25, 0.3, 0.35, 1)
            button.tag:SetText("")
        end
    end
end

function BisPreview.dressModel()
    if not model then return end
    pcall(model.SetUnit, model, "player")
    for _, info in ipairs(ALL) do
        local entry = state.sel[info.inv]
        if entry == NONE then
            if model.UndressSlot then pcall(model.UndressSlot, model, info.inv) end
        elseif entry and entry.link and GetInventoryItemID("player", info.inv) ~= entry.id then
            if info.inv == 16 then pcall(model.TryOn, model, entry.link, "MAINHANDSLOT")
            elseif info.inv == 17 then pcall(model.TryOn, model, entry.link, "SECONDARYHANDSLOT")
            else pcall(model.TryOn, model, entry.link) end
        end
    end
end

local function fmtAmount(amount, row)
    if row.cr then
        local pct = amount * ns.StatWeights.PerRating(row.cr)
        return format("%+.1f%%", pct)
    end
    if math.abs(amount - math.floor(amount + 0.5)) < 0.05 then return format("%+d", math.floor(amount + 0.5)) end
    return format("%+.1f", amount)
end

function BisPreview.refreshStats()
    local si = state.si
    local spec = ns:GetSpecList()[si]
    local diff, dpsMain, dpsRanged, score = BisPreview.changes(si, state.sel)
    local weights = spec and ns.StatWeights.For(si, spec, nil) or {}
    local rows = {}
    for order, row in ipairs(STAT_ROWS) do
        local amount = diff[row.key]

        local skip = (row.key == K.SDMG and (diff[K.SP] or diff[K.HEAL]))
        if amount and math.abs(amount) >= 0.5 and not skip then
            local weight = type(weights[row.key]) == "number" and weights[row.key] or 0
            rows[#rows + 1] = { label = statLabel(row), text = fmtAmount(amount, row), up = amount > 0, worth = math.abs(amount) * weight, order = order }
        end
    end
    if math.abs(dpsMain) >= 0.1 then
        rows[#rows + 1] = { label = L["주무기 초당 공격력"], text = format("%+.1f", dpsMain), up = dpsMain > 0, worth = math.abs(dpsMain) * 20, order = 0 }
    end
    if math.abs(dpsRanged) >= 0.1 then
        rows[#rows + 1] = { label = L["원거리 무기 초당 공격력"], text = format("%+.1f", dpsRanged), up = dpsRanged > 0, worth = math.abs(dpsRanged) * 20, order = 0 }
    end

    table.sort(rows, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.order < b.order
    end)
    scoreText:SetText(format(L["점수 %+.1f"], score) .. "  |cff9baabd(" .. (spec and spec.name or "") .. ")|r")
    if score >= 0 then scoreText:SetTextColor(0.41, 0.85, 0.64) else scoreText:SetTextColor(0.95, 0.45, 0.45) end

    local setRows = ns.SetBonus and ns.SetBonus.Rows(state.sel, BisPreview.currentSet()) or {}
    local room = #statLines - #setRows
    for i = #rows, math.max(room, 0) + 1, -1 do rows[i] = nil end
    for _, row in ipairs(setRows) do rows[#rows + 1] = row end
    for i, fs in ipairs(statLines) do
        local row = rows[i]
        if row then
            fs.left:SetText(row.label)
            fs.right:SetText(row.text)
            if row.up then fs.right:SetTextColor(0.41, 0.85, 0.64) else fs.right:SetTextColor(0.95, 0.45, 0.45) end
            if row.set then fs.left:SetTextColor(1, 0.82, 0) elseif i > 1 then fs.left:SetTextColor(0.93, 0.95, 0.97) end
            fs.left:Show(); fs.right:Show()
        else
            fs.left:Hide(); fs.right:Hide()
        end
        if fs.hit then
            fs.hit.row = row and row.set and row or nil
            fs.hit:EnableMouse(fs.hit.row ~= nil)
        end
    end
    if #rows == 0 then
        statLines[1].left:SetText(L["바뀌는 능력치가 없습니다."])
        statLines[1].left:SetTextColor(0.62, 0.68, 0.75)
        statLines[1].left:Show()
    elseif not rows[1].set then
        statLines[1].left:SetTextColor(0.93, 0.95, 0.97)
    end
    local note
    if ns.viewClass then note = L["다른 직업 보기: 지금 장비와 비교하지 않습니다."]
    elseif (ns.stats and ns.stats.pending or 0) > 0 then note = L["아이템 정보를 불러오는 중입니다..."]
    else note = L["칸을 누르면 2위·3위나 지금 장비로 바꿀 수 있습니다."] end
    noteText:SetText(note)
end

function BisPreview.refresh()
    if not frame or not frame:IsShown() then return end
    local specs = ns:GetSpecList()
    if not state.si or not specs[state.si] then state.si = (ns.db and ns.db.previewSpec) or 1 end
    if not specs[state.si] then state.si = 1 end
    local ref = currentReference()
    referenceButton:SetShown(#referenceSpecs() > 0)
    referenceButton:SetText(ref and (L["참고 장비"] .. " · " .. referenceName(ref)) or L["전문화별 참고 장비"])
    for i, tab in ipairs(specTabs) do
        local spec = specs[i]
        if spec then
            tab:SetText(spec.name)
            tab:Show()
            tab.sel:SetShown(i == state.si)
            if ns.Skin then ns.Skin.Select(tab, i == state.si) end
        else
            tab:Hide()
        end
    end
    if not state.custom then state.sel = BisPreview.defaultSet(state.si) end
    BisPreview.refreshSlots()
    BisPreview.dressModel()
    BisPreview.refreshStats()
end

function BisPreview.OnRanksUpdated()
    if frame and frame:IsShown() then
        if not state.custom then BisPreview.refresh() end
        if BisPreview.UpdateSetMenu then BisPreview.UpdateSetMenu() end
    end
end

function BisPreview.OnFiltersChanged()
    if not frame or not frame:IsShown() then return end
    state.custom = false
    menu:Hide()
end

local function assignSlot(sel, info, entry)
    if info.group == "FINGER" or info.group == "TRINKET" then
        local other = (info.inv == 11 and 12) or (info.inv == 12 and 11) or (info.inv == 13 and 14) or 13
        local otherEntry = sel[other]
        if otherEntry and otherEntry ~= NONE and entry and otherEntry.id == entry.id then sel[other] = sel[info.inv] end
    elseif info.inv == 16 then
        if entryLoc(entry) == "INVTYPE_2HWEAPON" then
            sel[17] = NONE
        elseif sel[17] == NONE then
            sel[17] = firstOther(ranked(state.si, "OFF"), entry and entry.id) or wornEntry(17)
        end
    elseif info.inv == 17 and sel[16] and sel[16] ~= NONE and entryLoc(sel[16]) == "INVTYPE_2HWEAPON" then
        local replacement = firstOther(ranked(state.si, "MAIN1H"), entry and entry.id) or wornEntry(16)
        sel[16] = entryLoc(replacement) ~= "INVTYPE_2HWEAPON" and replacement or NONE
    end
    sel[info.inv] = entry
end

local function refreshSelection()
    state.custom = true
    menu:Hide()
    BisPreview.refreshSlots()
    BisPreview.dressModel()
    BisPreview.refreshStats()
end

local function choose(info, entry)
    assignSlot(state.sel, info, entry)
    enforceEquipmentLimits(state.sel, { info.inv })
    refreshSelection()
end

local menuRows = {}
local menuItems, menuOffset = {}, 0
local MENU_VISIBLE_ROWS = 14
local function menuRow(i)
    local row = menuRows[i]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.level = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.level:SetPoint("RIGHT", -6, 0)
    row.level:SetWidth(100)
    row.level:SetJustifyH("RIGHT")
    row.level:SetWordWrap(false)
    row.details = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.details:SetPoint("RIGHT", row.level, "LEFT", -8, 0)
    row.details:SetWidth(214)
    row.details:SetTextColor(0.655, 0.725, 0.773)
    row.details:SetJustifyH("LEFT")
    row.details:SetWordWrap(false)
    row.recommendedSpec = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.recommendedSpec:SetPoint("RIGHT", row.details, "LEFT", -8, 0)
    row.recommendedSpec:SetWidth(92)
    row.recommendedSpec:SetTextColor(0.52, 0.83, 0.70)
    row.recommendedSpec:SetJustifyH("LEFT")
    row.recommendedSpec:SetWordWrap(false)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row:SetScript("OnEnter", function(self)
        if not self.entry or self.entry == NONE or not self.entry.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.entry.link)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    menuRows[i] = row
    return row
end

local function renderMenu()
    local isSetMenu = menu.owner == setButton
    local rowWidth = isSetMenu and 648 or 330
    local y = -8
    local shown = math.min(MENU_VISIBLE_ROWS, #menuItems - menuOffset)
    for i = 1, shown do
        local item = menuItems[menuOffset + i]
        local row = menuRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 6, y)
        row:SetSize(rowWidth, 24)
        local rightInset = item.recommendedSpec and 434 or item.details and 334 or item.levelText and 112 or 6
        row.text:SetPoint("RIGHT", -rightInset, 0)
        row.level:SetText(item.levelText or "")
        if item.levelText then ns.UIKit:FitFontString(row.level, 100, 1) end
        row.details:SetText(item.details or "")
        row.details:SetShown(item.details ~= nil)
        if item.details then ns.UIKit:FitFontString(row.details, 214, 1) end
        row.recommendedSpec:SetShown(item.recommendedSpec ~= nil)
        row.recommendedSpec:SetText(item.recommendedSpec and L[item.recommendedSpec] or "")
        if item.recommendedSpec then ns.UIKit:FitFontString(row.recommendedSpec, 92, 1) end
        if item.header then
            row.entry = nil
            row.icon:Hide()
            row.text:SetText("|cfff1bd57" .. item.header .. "|r")
            row:SetScript("OnClick", nil)
            row:EnableMouse(false)
        elseif item.action then
            row.entry = nil
            row.icon:Hide()
            row.text:SetText(item.label)
            row:SetScript("OnClick", item.action)
            row:EnableMouse(true)
        else
            local entry = item.entry
            row.entry = entry
            row.icon:Show()
            row.icon:SetTexture(entry.rec and entry.rec.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.id)) or 134400)
            local r, g, b = qualityColor(entry.quality)
            local name = entry.name or (entry.link and entry.link:match("%[(.-)%]")) or ("#" .. entry.id)
            if entry.reference and entry.req and entry.req > 0 then
                name = name .. "  " .. format(L["요구 %d"], entry.req)
            end
            local place = tagFor(entry)
            local scoreText = entry.score and not entry.relic and ("  |cff9baabd" .. format(L["점수 %.1f"], entry.score) .. "|r") or ""
            row.text:SetText(format("|cff%02x%02x%02x%s|r  %s%s", r * 255, g * 255, b * 255, name, place, scoreText))
            row:EnableMouse(true)
            row:SetScript("OnClick", item.pick)
        end
        ns.UIKit:FitFontString(row.text, rowWidth - 30 - rightInset, 1)
        row:Show()
        y = y - 24
    end
    for i = shown + 1, #menuRows do menuRows[i]:Hide() end
    local scrollable = #menuItems > MENU_VISIBLE_ROWS
    menu.range:SetShown(scrollable)
    if scrollable then menu.range:SetText(format("%d–%d / %d", menuOffset + 1, menuOffset + shown, #menuItems)) end
    menu:SetSize(rowWidth + 12, -y + (scrollable and 24 or 8))
end

local function openMenu(items, button, below, preserveOffset)
    if #items == 0 then menu:Hide(); return end
    menuItems = items
    menuOffset = preserveOffset and math.max(0, math.min(menuOffset, #items - MENU_VISIBLE_ROWS)) or 0
    menu.owner = button
    renderMenu()
    menu:ClearAllPoints()
    if below then
        menu:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
    else
        menu:SetPoint("TOPLEFT", button, "TOPRIGHT", 4, 0)
    end
    menu:Show()
    menu:Raise()
end

local function refreshReferenceEntry(entry, id)
    if not entry or entry == NONE or not entry.reference or entry.id ~= id or entry.name then return false end
    local name, link, quality, ilvl, req = ns:GetCachedItemInfo(id)
    if not name then return false end
    entry.name, entry.link, entry.quality, entry.ilvl, entry.req = name, link or entry.link, quality, ilvl or 0, req
    return true
end

local function referenceEntry(id)
    local rec = ns.index[id]
    if not rec or not ns:IsArmorMaterialAllowed(rec) or not ns:IsItemSourceAllowed(rec) then return end
    local entry = { id = id, link = "item:" .. id, ilvl = 0, reference = true }
    if refreshReferenceEntry(entry, id) or ns:RequestItem(id) then return entry end
end

function BisPreview.openMenu(info, button)
    local items, listed = {}, {}
    local function addHeader(text) items[#items + 1] = { header = text } end
    local function addEntry(entry)
        items[#items + 1] = { entry = entry, pick = function() choose(info, entry) end }
        listed[entry.id] = true
    end
    local groups = info.group == "MAIN" and { "MAIN2H", "MAIN1H" } or { info.group }
    local ref = currentReference()
    if ref then
        local known = {}
        for _, key in ipairs(groups) do
            for _, entry in ipairs(ranked(state.si, key)) do known[entry.id] = entry end
        end
        local showHeader = true
        for _, key in ipairs(groups) do
            for _, id in ipairs(ref[3][key] or {}) do
                if not listed[id] then
                    local entry = known[id] or referenceEntry(id)
                    if entry then
                        if showHeader then addHeader(L["참고 장비"]); showHeader = false end
                        addEntry(entry)
                    end
                end
            end
        end
    end
    for _, key in ipairs(groups) do
        local showHeader = ref or info.group == "MAIN"
        for _, entry in ipairs(ranked(state.si, key)) do
            if not listed[entry.id] then
                if showHeader then
                    addHeader(info.group == "MAIN" and groupByKey(key).label or L["추천 장비"])
                    showHeader = false
                end
                addEntry(entry)
            end
        end
    end
    local worn = wornEntry(info.inv)
    if worn then addHeader(L["지금 장비"]); addEntry(worn) end
    openMenu(items, button)
end

local function openReferenceMenu()
    if menu:IsShown() and menu.owner == referenceButton then menu:Hide(); return end
    local items, selected = {}, currentReference()
    local function add(label, spec)
        if spec == selected then label = "|cfff1bd57> |r" .. label end
        items[#items + 1] = { label = label, action = function()
            state.reference = spec
            menu:Hide()
            BisPreview.refresh()
        end }
    end
    add(L["기본 추천만 보기"])
    for _, spec in ipairs(referenceSpecs()) do add(referenceName(spec), spec) end
    openMenu(items, referenceButton, true)
end

local function slotsForSetItem(rec, canDualWield)
    local slots = {}
    for _, info in ipairs(ALL) do
        local group = info.group == "MAIN" and (rec.loc == "INVTYPE_2HWEAPON" and "MAIN2H" or "MAIN1H") or info.group
        local rule = groupByKey(group)
        if rule.locs[rec.loc] or (canDualWield and group == "OFF" and ns.OFF_EXTRA_LOCS[rec.loc]) then
            slots[#slots + 1] = info
        end
    end
    return slots
end

local function pickSetSlot(piece, selected)
    for _, info in ipairs(piece.slots) do
        if not selected[info.inv] and (info.inv ~= 17 or entryLoc(selected[16]) ~= "INVTYPE_2HWEAPON")
            and (info.inv ~= 16 or entryLoc(piece.entry) ~= "INVTYPE_2HWEAPON" or not selected[17]) then return info end
    end
end

function BisPreview.WearableSets(level)
    local sets, pending = {}, {}
    local class = ns:GetActiveClassToken()
    local rules = ns.CLASS_RULES[class]
    local canDualWield = rules and rules.dualWield and level >= (ns.DUAL_WIELD_LEVEL[class] or 99)
    local classSpecs = {}
    for _, spec in ipairs(ns:GetSpecList()) do classSpecs[spec.nameKo] = true end
    local function addSet(setID, total, ids, variantSpec)
        local pieces, selected, used, count = {}, {}, {}, 0
        local minItemLevel, maxItemLevel
        for _, id in ipairs(ids) do
            local rec = ns.index[id]

            local previewOnly = variantSpec and (not rec or ns:HasOnlyUnknownSource(rec))
            if previewOnly and not rec then rec = ns.GearScoringEngine.constructRecord(id) end
            if rec and ns:IsArmorMaterialAllowed(rec) and ns:IsItemUsableByActiveClass(rec)
                and (previewOnly or ns:IsItemSourceAllowed(rec, nil, level)) then
                local name, link, quality, ilvl, req = ns:GetCachedItemInfo(id)
                if not name then
                    if ns:RequestItem(id) then pending[id] = true end
                elseif (req or 0) <= level and ns:IsItemUsableByActiveClass(rec, id) then
                    local slots = slotsForSetItem(rec, canDualWield)
                    if #slots > 0 then
                        local itemLevel = ilvl or 0
                        if itemLevel > 0 then
                            minItemLevel = math.min(minItemLevel or itemLevel, itemLevel)
                            maxItemLevel = math.max(maxItemLevel or itemLevel, itemLevel)
                        end
                        local entry = { id = id, name = name, link = link or "item:" .. id,
                            quality = quality, ilvl = itemLevel, req = req or 0, rec = rec, previewOnly = previewOnly }
                        local piece = { entry = entry, slots = slots }
                        pieces[#pieces + 1] = piece
                        local info = pickSetSlot(piece, selected)
                        if info and acceptEquipmentLimit(used, entry) then
                            piece.setSlot = info
                            selected[info.inv], count = entry, count + 1
                        end
                    end
                end
            end
        end
        if count > 0 then
            local name = ns.SetBonus.Texts(setID, pieces[1].entry.id) or pieces[1].entry.name
            sets[#sets + 1] = { id = setID, key = variantSpec and (setID .. ":" .. variantSpec) or setID,
                name = name, pieces = pieces, count = count, total = total,
                minItemLevel = minItemLevel, maxItemLevel = maxItemLevel,
                recommendedSpec = variantSpec or ns.SET_RECOMMENDED_SPEC[setID] }
        end
    end
    for setID, data in pairs(ns.SetData or {}) do
        local variants = ns.SET_SPEC_VARIANTS[setID]
        if variants then
            local specByItem, itemsBySpec = {}, {}
            for spec, ids in pairs(variants) do
                for _, id in ipairs(ids) do specByItem[id] = spec end
            end
            for _, id in ipairs(data[3]) do
                local spec = specByItem[id] or false
                local ids = itemsBySpec[spec]
                if not ids then
                    ids = {}
                    itemsBySpec[spec] = ids
                end
                ids[#ids + 1] = id
            end
            for spec, ids in pairs(itemsBySpec) do
                if not spec or classSpecs[spec] then addSet(setID, data[1], ids, spec or nil) end
            end
        else
            addSet(setID, data[1], data[3])
        end
    end
    table.sort(sets, function(a, b)
        local aMax, bMax = a.maxItemLevel or 0, b.maxItemLevel or 0
        if aMax ~= bMax then return aMax > bMax end
        local aMin, bMin = a.minItemLevel or 0, b.minItemLevel or 0
        if aMin ~= bMin then return aMin > bMin end
        if a.name ~= b.name then return a.name < b.name end
        if a.id ~= b.id then return a.id < b.id end
        return (a.recommendedSpec or "") < (b.recommendedSpec or "")
    end)
    return sets, pending
end

local pendingSetItems, openedSet, recommendedSetsOnly
local function tryOnSet(set)
    local preferred = {}
    for _, piece in ipairs(set.pieces) do
        if piece.setSlot then
            assignSlot(state.sel, piece.setSlot, piece.entry)
            preferred[#preferred + 1] = piece.setSlot.inv
        end
    end
    enforceEquipmentLimits(state.sel, preferred)
    refreshSelection()
end

local function setLabel(set)
    return format("%s (%d/%d)", set.name, set.count, set.total)
end

local function itemLevelLabel(minimum, maximum)
    local label = L["아이템 레벨"] .. " "
    if not minimum or minimum <= 0 then return label .. "—" end
    if maximum and minimum ~= maximum then return label .. format("%d–%d", minimum, maximum) end
    return label .. format("%d", minimum)
end

local ARMOR_MATERIALS = { "천", "가죽", "사슬", "판금" }
local ACCESSORY_SLOTS = { INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true }

local function setPieceKind(rec)
    if rec.classID == ns.CLASS_WEAPON then return L["무기"] end
    if ACCESSORY_SLOTS[rec.loc] then return L["장신구"] end
    if rec.classID == ns.CLASS_ARMOR then
        local material = ARMOR_MATERIALS[rec.subID] or (rec.subID == 6 and "방패")
        return L["방어구"] .. (material and (" (" .. L[material] .. ")") or "")
    end
end

local function setDetails(pieces)
    local parts, kinds, qualities = {}, {}, {}
    for _, piece in ipairs(pieces) do
        local entry = piece.entry
        local kind = setPieceKind(entry.rec)
        if kind and not kinds[kind] then
            kinds[kind] = true
            parts[#parts + 1] = kind
        end
        if entry.quality ~= nil then qualities[entry.quality] = true end
    end
    local grades = {}
    local catalog = ns.CatalogSearchWindow
    for grade = 0, 8 do
        if qualities[grade] then
            grades[#grades + 1] = catalog and catalog.resolveQualityName(grade) or _G["ITEM_QUALITY" .. grade .. "_DESC"]
        end
    end
    if #grades > 0 then parts[#parts + 1] = table.concat(grades, " / ") end
    return #parts > 0 and table.concat(parts, " · ") or nil
end

local function openSetMenu(setKey, preserveOffset)
    local sets, pending = BisPreview.WearableSets(UnitLevel("player") or 1)
    local loading = next(pending) or ns.indexState == "running"
    local items, current = {}
    for _, set in ipairs(sets) do if set.key == setKey then current = set; break end end
    openedSet, pendingSetItems = current and current.key, pending
    if current then
        items[#items + 1] = { label = "‹ " .. L["세트 목록"], action = function() openSetMenu() end }
        items[#items + 1] = { label = L["세트 착용"] .. " · " .. setLabel(current),
            levelText = itemLevelLabel(current.minItemLevel, current.maxItemLevel), details = setDetails(current.pieces),
            recommendedSpec = current.recommendedSpec, action = function() tryOnSet(current) end }
        local ordered = { unpack(current.pieces) }
        table.sort(ordered, function(a, b)
            if a.entry.ilvl ~= b.entry.ilvl then return a.entry.ilvl > b.entry.ilvl end
            return a.entry.id < b.entry.id
        end)
        for _, piece in ipairs(ordered) do
            local details = setDetails({ piece })
            if piece.entry.previewOnly then details = details and (details .. " · " .. L["획득처 미확인"]) or L["획득처 미확인"] end
            items[#items + 1] = { entry = piece.entry, levelText = itemLevelLabel(piece.entry.ilvl), details = details, pick = function()
                local info = piece.setSlot or piece.slots[1]
                choose(info, piece.entry)
            end }
        end
    else
        local spec = ns:GetSpecList()[state.si or 1]
        if spec then
            items[1] = {
                label = recommendedSetsOnly and L["전체 착용 가능 세트 보기"] or format(L["%s 권장 세트만 보기"], spec.name),
                action = function()
                    recommendedSetsOnly = not recommendedSetsOnly
                    openSetMenu()
                end,
            }
        end
        for _, set in ipairs(sets) do
            if not recommendedSetsOnly or (spec and set.recommendedSpec == spec.nameKo) then
                items[#items + 1] = { label = setLabel(set), levelText = itemLevelLabel(set.minItemLevel, set.maxItemLevel),
                    details = setDetails(set.pieces), recommendedSpec = set.recommendedSpec,
                    action = function() openSetMenu(set.key) end }
            end
        end
        if #items == (spec and 1 or 0) and not loading then
            items[#items + 1] = { header = recommendedSetsOnly and L["현재 조건에 맞는 권장 세트가 없습니다."]
                or L["착용할 수 있는 세트가 없습니다."] }
        end
    end
    if loading then
        items[#items + 1] = { header = L["세트 장비 불러오는 중"] }
    end
    openMenu(items, setButton, true, preserveOffset)
end

function BisPreview.UpdateSetMenu()
    if menu and menu:IsShown() and menu.owner == setButton then openSetMenu(openedSet, true) end
end

local function addSlotHint(tip)
    tip:AddLine(L["클릭: 다른 순위 고르기"], 0.294, 0.784, 0.910)
end

local slotHintHooked
local function hookSlotHint()
    if slotHintHooked ~= nil then return slotHintHooked end
    slotHintHooked = false
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        local ok = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tip, data)
            if tip ~= GameTooltip then return end
            local okOwner, owner = pcall(tip.GetOwner, tip)
            if not okOwner or type(owner) ~= "table" or not owner.isTryOnSlot then return end
            local entry = state.sel[owner.slotInv]
            if not entry or entry == NONE or not entry.link then return end
            local itemID
            if type(data) == "table" then itemID = data.id end
            if issecretvalue and issecretvalue(itemID) then itemID = nil end
            if type(itemID) == "number" and type(entry.id) == "number" and itemID ~= entry.id then return end
            pcall(addSlotHint, tip)
        end)
        slotHintHooked = ok and true or false
    end
    return slotHintHooked
end

local function makeSlot(info, x, y)
    local button = CreateFrame("Button", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(SLOT, SLOT)
    button:SetPoint("TOPLEFT", x, y)
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
        button:SetBackdropColor(0.05, 0.07, 0.09, 0.9)
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 2, -2)
    button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.tag = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.tag:SetPoint("TOP", button, "BOTTOM", 0, -1)
    button.tag:SetJustifyH("CENTER")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.isTryOnSlot = true
    button.slotInv = info.inv
    button:SetScript("OnClick", function(self, mouse)
        local entry = state.sel[info.inv]
        if mouse == "RightButton" then
            if entry and entry ~= NONE and entry.id and ns.OpenInMapFinder then ns:OpenInMapFinder(entry.id, entry.rec, entry.link) end
            return
        end
        if menu:IsShown() and menu.owner == self then menu:Hide(); return end
        menu.owner = self
        BisPreview.openMenu(info, self)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local entry = state.sel[info.inv]
        if entry and entry ~= NONE and entry.link then
            local viaPostCall = hookSlotHint()
            GameTooltip:SetHyperlink(entry.link)
            if not viaPostCall then addSlotHint(GameTooltip) end
        else
            local group = info.group == "MAIN" and groupByKey("MAIN1H") or groupByKey(info.group)
            GameTooltip:AddLine(entry == NONE and info.inv == 17 and L["(양손 무기)"] or (group and group.label or ""), 1, 1, 1)
            addSlotHint(GameTooltip)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    slotButtons[info.inv] = button
end

function BisPreview.build()
    frame = CreateFrame("Frame", "BayzUIBestGearTryOn", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ns.ApplyWindowTheme(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    bg:SetColorTexture(0.071, 0.094, 0.122, 1)
    bg:SetPoint("TOPLEFT", 3, -3)
    bg:SetPoint("BOTTOMRIGHT", -3, 3)
    frame:Hide()
    tinsert(UISpecialFrames, "BayzUIBestGearTryOn")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", 18, -14)
    title:SetText(L["BiS 착용 보기"])
    local close = ns.CreateStyledButton(frame, 22, 22, "X", false, function() frame:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -8)

    specTabs = {}
    for i = 1, 4 do
        local tab = ns.CreateStyledButton(frame, 118, 22, "", false, function()
            state.si, state.custom = i, false
            if ns.db then ns.db.previewSpec = i end
            menu:Hide()
            BisPreview.refresh()
        end)
        tab:SetPoint("TOPLEFT", 16 + (i - 1) * 124, -40)
        tab.sel = tab:CreateTexture(nil, "OVERLAY")
        tab.sel:SetPoint("BOTTOMLEFT", 2, 1)
        tab.sel:SetPoint("BOTTOMRIGHT", -2, 1)
        tab.sel:SetHeight(2)
        tab.sel:SetColorTexture(0.945, 0.741, 0.341, 1)
        specTabs[i] = tab
    end
    referenceButton = ns.CreateStyledButton(frame, 154, 22, "", false, openReferenceMenu)
    referenceButton:SetPoint("TOPRIGHT", -16, -40)
    referenceButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L["전문화별 참고 장비"], 1, 1, 1)
        ns:AddTooltipText(GameTooltip, L["전문화를 고른 뒤 장비 슬롯을 클릭하면 그 전문화의 참고 후보가 위에 표시됩니다."], 0.8, 0.8, 0.8)
        ns:AddTooltipText(GameTooltip, L["후보를 직접 고르면 미리보기 장비가 바뀝니다. 기본 추천만 보기로 참고 후보를 숨길 수 있습니다."], 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    referenceButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    setButton = ns.CreateStyledButton(frame, 108, 22, L["세트 장비"], false, function()
        if menu:IsShown() and menu.owner == setButton then menu:Hide(); return end
        recommendedSetsOnly = false
        openSetMenu()
    end)
    setButton:SetPoint("RIGHT", referenceButton, "LEFT", -8, 0)

    model = CreateFrame("DressUpModel", nil, frame)
    model:SetPoint("TOPLEFT", MODEL_X, TOP)
    model:SetSize(MODEL_W, MODEL_H)
    model:EnableMouse(true)
    model:SetScript("OnMouseDown", function(self) self.dragX = GetCursorPosition() end)
    model:SetScript("OnMouseUp", function(self) self.dragX = nil end)
    model:SetScript("OnHide", function(self) self.dragX = nil end)
    model:SetScript("OnUpdate", function(self)
        if not self.dragX then return end
        local x = GetCursorPosition()
        self.facing = (self.facing or 0) + (x - self.dragX) * 0.012
        self.dragX = x
        pcall(self.SetFacing, self, self.facing)
    end)
    local modelBg = frame:CreateTexture(nil, "BORDER")
    modelBg:SetPoint("TOPLEFT", model, "TOPLEFT")
    modelBg:SetPoint("BOTTOMRIGHT", model, "BOTTOMRIGHT")
    modelBg:SetColorTexture(0.04, 0.055, 0.07, 0.9)
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOP", model, "BOTTOM", 0, -4)
    hint:SetText(L["끌어서 돌리기"])

    for i, info in ipairs(LEFT) do makeSlot(info, LEFT_X, TOP - (i - 1) * (SLOT + 22)) end
    for i, info in ipairs(RIGHT) do makeSlot(info, RIGHT_X, TOP - (i - 1) * (SLOT + 6) + 0) end
    local weaponsX = MODEL_X + (MODEL_W - (3 * SLOT + 2 * 16)) / 2
    for i, info in ipairs(BOTTOM) do makeSlot(info, weaponsX + (i - 1) * (SLOT + 16), TOP - MODEL_H - 26) end

    for _, info in ipairs(RIGHT) do
        local button = slotButtons[info.inv]
        button.tag:ClearAllPoints()
        button.tag:SetPoint("LEFT", button, "RIGHT", 4, 0)
        button.tag:SetJustifyH("LEFT")
    end

    local statsTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    statsTitle:SetPoint("TOPLEFT", STATS_X, TOP + 2)
    statsTitle:SetText(L["능력치 변화"])
    local statsSub = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statsSub:SetPoint("TOPLEFT", statsTitle, "BOTTOMLEFT", 0, -4)
    statsSub:SetText(L["지금 장비 → 고른 장비"])
    scoreText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    scoreText:SetPoint("TOPLEFT", statsSub, "BOTTOMLEFT", 0, -10)
    statLines = {}
    local statsW = WIDTH - STATS_X - 18
    for i = 1, 16 do
        local left = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        left:SetPoint("TOPLEFT", scoreText, "BOTTOMLEFT", 0, -10 - (i - 1) * 18)
        left:SetWidth(statsW - 70)
        left:SetJustifyH("LEFT")
        left:SetWordWrap(false)
        local right = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        right:SetPoint("TOPRIGHT", scoreText, "BOTTOMLEFT", statsW, -10 - (i - 1) * 18)
        right:SetJustifyH("RIGHT")

        local hit = CreateFrame("Frame", nil, frame)
        hit:SetPoint("TOPLEFT", left, "TOPLEFT", 0, 2)
        hit:SetSize(statsW, 18)
        hit:SetScript("OnEnter", function(self)
            if not self.row or not ns.SetBonus then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if ns.SetBonus.FillTooltip(GameTooltip, self.row) then GameTooltip:Show() else GameTooltip:Hide() end
        end)
        hit:SetScript("OnLeave", function() GameTooltip:Hide() end)

        hit:EnableMouse(false)
        statLines[i] = { left = left, right = right, hit = hit }
    end

    noteText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    noteText:SetPoint("BOTTOMLEFT", 18, 16)
    noteText:SetJustifyH("LEFT")
    local currentBtn = ns.CreateStyledButton(frame, 96, 22, L["지금 장비"], false, function()
        state.custom = true
        state.sel = BisPreview.currentSet()
        menu:Hide()
        BisPreview.refreshSlots(); BisPreview.dressModel(); BisPreview.refreshStats()
    end)
    currentBtn:SetPoint("BOTTOMRIGHT", -16, 12)
    local bisBtn = ns.CreateStyledButton(frame, 96, 22, L["모두 BiS"], true, function()
        state.custom = false
        menu:Hide()
        BisPreview.refresh()
    end)
    bisBtn:SetPoint("RIGHT", currentBtn, "LEFT", -6, 0)

    menu = CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu.range = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    menu.range:SetPoint("BOTTOMRIGHT", -9, 9)
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(_, delta)
        menuOffset = math.max(0, math.min(#menuItems - MENU_VISIBLE_ROWS, menuOffset - delta * 3))
        renderMenu()
    end)
    menu:SetScript("OnHide", function() menuItems, menuOffset = {}, 0 end)
    ns.ApplyWindowTheme(menu)
    local menuBg = menu:CreateTexture(nil, "BACKGROUND", nil, -8)
    menuBg:SetColorTexture(0.071, 0.094, 0.122, 1)
    menuBg:SetPoint("TOPLEFT", 3, -3)
    menuBg:SetPoint("BOTTOMRIGHT", -3, 3)
    menu:Hide()
    frame:HookScript("OnHide", function() menu:Hide() end)

    frame:SetScript("OnShow", function()
        ns:Refresh(true)
        if ns.indexState ~= "done" and not ns.indexBaseReady then BisPreview.refresh() end
    end)
    frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    pcall(frame.RegisterEvent, frame, "GET_ITEM_INFO_RECEIVED")
    pcall(frame.RegisterEvent, frame, "ITEM_DATA_LOAD_RESULT")
    local setMenuUpdatePending
    frame:SetScript("OnEvent", function(_, event, id, ok)
        if not frame:IsShown() then return end
        if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
            if pendingSetItems and pendingSetItems[id] and menu:IsShown() and menu.owner == setButton and not setMenuUpdatePending then
                setMenuUpdatePending = true
                C_Timer.After(0.15, function()
                    setMenuUpdatePending = nil
                    BisPreview.UpdateSetMenu()
                end)
            end
            if not ok then return end
            local changed = false
            for _, row in ipairs(menuItems) do
                if refreshReferenceEntry(row.entry, id) then changed = true end
            end
            if changed and menu:IsShown() then renderMenu() end
            changed = false
            for _, entry in pairs(state.sel) do
                if refreshReferenceEntry(entry, id) or (entry ~= NONE and entry.reference and entry.id == id) then
                    changed = true
                end
            end
            if changed then BisPreview.refreshSlots(); BisPreview.dressModel(); BisPreview.refreshStats() end
        else
            if state.custom then BisPreview.refreshSlots(); BisPreview.refreshStats() else BisPreview.refresh() end
        end
    end)
end

function BisPreview.IsShown()
    return frame and frame:IsShown()
end

function BisPreview.RefreshFilteredRanks()
    if not frame or not frame:IsShown() then return end
    ns:Refresh(true)
end

function ns:ToggleBisPreview()
    if not frame then BisPreview.build() end
    if frame:IsShown() then frame:Hide(); return end
    state.custom = false
    frame:Show()
end
