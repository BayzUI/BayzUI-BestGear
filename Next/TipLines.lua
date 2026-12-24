local ADDON, ns = ...

local type, pairs, next, tonumber, rawget, pcall, setmetatable = type, pairs, next, tonumber, rawget, pcall, setmetatable
local floor, format, sub, byte, gsub, concat = math.floor, string.format, string.sub, string.byte, string.gsub, table.concat

local Core = ns.Core

local TipLines = {}
ns.TipLines = TipLines

TipLines.MAX_SOURCES = 5
TipLines.TAG = "BayzUI - Best Gear"
TipLines.LINE = 64

local TOOLTIP_ADDON = "BayzUI-Tooltip"
local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }
local SEPARATORS = { " / ", ", ", " · ", "; ", ". " }
local HELD = 40
local REFILL = "tip-refill"
local REFILLS = 4

local wired = false
local suppressed = false
local rev = 0
local built, builtCount = {}, 0
local drawn = setmetatable({}, { __mode = "k" })
local refills = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local shrunk = {}
local counts = { drawn = 0, built = 0, refilled = 0 }
local compared = false

local function loaded(name)
    local ok, yes = pcall(C_AddOns.IsAddOnLoaded, name)
    return ok and yes and true or false
end

local function drawnElsewhere()
    local by = ns.tooltipLinesBy
    if type(by) == "string" and by ~= TOOLTIP_ADDON and loaded(by) then return true end
    return loaded(TOOLTIP_ADDON)
end

local function familyLinesOn()
    local share = rawget(_G, "BayzUI_Share") or ns.Share
    if type(share) ~= "table" or type(share.TooltipLinesOn) ~= "function" then return true end
    local ok, on = pcall(share.TooltipLinesOn)
    return not ok or on ~= false
end

local function isGameTooltip(tooltip)
    if type(tooltip) ~= "table" then return false end
    for i = 1, #TOOLTIPS do
        if rawget(_G, TOOLTIPS[i]) == tooltip then return true end
    end
    return false
end

local function insideOurWindow(tooltip)
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    local steps = 0
    while ok and type(owner) == "table" and steps < 12 do
        if owner.bgfWindow then return true end
        if type(owner.GetParent) ~= "function" then return false end
        ok, owner = pcall(owner.GetParent, owner)
        steps = steps + 1
    end
    return false
end

function TipLines.Wanted(tooltip)
    local db = ns.db
    if not db or db.itemTooltip == false or not familyLinesOn() then return false end
    if not isGameTooltip(tooltip) then return false end
    if tooltip == rawget(_G, "GameTooltip") and (suppressed or insideOurWindow(tooltip)) then return false end
    return true
end

function TipLines.Suppress(on) suppressed = on and true or false end

local function width(text)
    local n = 0
    for i = 1, #text do
        local b = byte(text, i)
        if b < 128 then n = n + 1 elseif b >= 224 then n = n + 2 elseif b >= 192 then n = n + 1 end
    end
    return n
end

local function tidy(line)
    line = gsub(line, " +$", "")
    if sub(line, -2) == " /" then return sub(line, 1, -3) end
    if sub(line, -3) == " \194\183" then return sub(line, 1, -4) end
    return line
end

local function addLine(out, text, r, g, b)
    if type(text) ~= "string" or text == "" then return end
    if width(text) <= TipLines.LINE then
        out[#out + 1] = { text, r, g, b }
        return
    end
    local pieces = {}
    local depth, from, i, n = 0, 1, 1, #text
    while i <= n do
        local c = sub(text, i, i)
        if c == "(" or c == "[" then
            depth = depth + 1
        elseif c == ")" or c == "]" then
            if depth > 0 then depth = depth - 1 end
        elseif depth == 0 then
            for s = 1, #SEPARATORS do
                local sep = SEPARATORS[s]
                if sub(text, i, i + #sep - 1) == sep then
                    pieces[#pieces + 1] = sub(text, from, i + #sep - 1)
                    from = i + #sep
                    i = from - 1
                    break
                end
            end
        end
        i = i + 1
    end
    if from <= n then pieces[#pieces + 1] = sub(text, from) end
    local line = ""
    for p = 1, #pieces do
        if line ~= "" and line ~= "    " and width(line) + width(pieces[p]) > TipLines.LINE then
            out[#out + 1] = { tidy(line), r, g, b }
            line = "    "
        end
        line = line .. pieces[p]
    end
    line = tidy(line)
    if line ~= "" then out[#out + 1] = { line, r, g, b } end
end

local function tooltipAddonHasSource(id)
    if not loaded(TOOLTIP_ADDON) then return false end
    local tip = rawget(_G, "BayzUI_Tooltip")
    local item = type(tip) == "table" and type(tip.db) == "table" and tip.db.item or nil
    if type(item) ~= "table" or item.showSourceInfo == false then return false end
    if type(tip.ItemSourceDB) == "table" and tip.ItemSourceDB[id] then return true end
    if type(tip.CraftedItemDB) == "table" and tip.CraftedItemDB[id] then return true end
    local share = rawget(_G, "BayzUI_Share") or ns.Share
    if type(share) == "table" and type(share.ItemSourceLines) == "function" and share.itemLinesBy == TOOLTIP_ADDON then
        local ok, lines = pcall(share.ItemSourceLines, id)
        if ok and type(lines) == "table" and #lines > 0 then return true end
    end
    return false
end

local function marks(out, id)
    local Ranking, class = ns.Ranking, ns.player.class
    if not (Ranking and class) or ns.viewClass then return end
    local specs = ns.Rules.specs[class]
    for i = 1, specs and #specs or 0 do
        local _, complete, bis = Ranking.Rank(i, id)
        if complete and bis then
            local name = ns.T(specs[i].ko, specs[i].en)
            if bis == 2 then
                out[#out + 1] = { "[BiS] " .. name, 1, 0.82, 0 }
            else
                out[#out + 1] = { ns.T("BiS 대안: ", "BiS alternative: ") .. name, 0.9, 0.8, 0.4 }
            end
        end
    end
end

local function estimate(out, id)
    local est = ns.Sources.Text.Estimate(id)
    if not est then return false end
    addLine(out, ns.T("추정 획득처: ", "Likely source: ") .. est.long, 0.75, 0.75, 0.75)
    if est.wide then
        out[#out + 1] = { ns.F("(번호대 #%d 근처 아이템들이 모두 이 종류 · 구체적인 곳은 모름)",
            "(every item near #%d is of this kind; the place is not known)", est.near), 0.55, 0.55, 0.55 }
    else
        out[#out + 1] = { ns.F("(번호가 가까운 아이템 #%d 기준%s)", "(from the nearby item #%d%s)", est.near,
            est.sure and ns.T(", 앞뒤 모두 같은 곳", ", same on both sides") or ""), 0.55, 0.55, 0.55 }
    end
    return true
end

local function sourceLines(out, id)
    local Sources = ns.Sources
    local rows, complete = Sources.Of(id)
    if not rows then

        if complete == false then out[#out + 1] = { ns.T("획득처 불러오는 중…", "Loading sources…"), 0.6, 0.6, 0.6 } end
        return false, false
    end
    local text = Sources.Text
    local shown, total, onlyUnknown, craft = 0, 0, true, false
    for i = 1, #rows do
        local row = rows[i]
        if Sources.Open(row, id) then
            total = total + 1
            if row.kind ~= "unknown" then onlyUnknown = false end
            if shown < TipLines.MAX_SOURCES then
                shown = shown + 1
                local line = text.Detailed(row)
                if row.kind == "craft" then
                    addLine(out, line, 0.4, 0.8, 1)
                    if not craft then
                        local details = text.CraftLines(id)
                        for j = 1, details and #details or 0 do addLine(out, details[j], 0.7, 0.85, 1) end
                        craft = details ~= nil
                    end
                elseif row.kind == "quest" then
                    addLine(out, line, 1, 0.8, 0.3)
                elseif row.kind == "vendor" then
                    addLine(out, line, 0.6, 1, 0.6)
                else
                    addLine(out, line, 0.85, 0.85, 0.85)
                end
            end
        end
    end
    if total > shown then out[#out + 1] = { ns.F("... 외 %d곳", "... and %d more", total - shown), 0.6, 0.6, 0.6 } end
    if total == 0 then out[#out + 1] = { ns.T("획득처 정보 없음", "No source information"), 0.6, 0.6, 0.6 } end
    if onlyUnknown then estimate(out, id) end
    return total > 0 and not onlyUnknown, craft
end

function TipLines.Lines(id)
    id = Core.Num(id)
    if not wired or not id then return {}, false, false end
    local keep = built[id]
    if keep and keep.rev == rev then return keep.lines, keep.covers, keep.craft end
    local lines = {}
    local covers, craft = false, false
    if ns.Sources.IsGear(id) then
        marks(lines, id)
        if not tooltipAddonHasSource(id) then covers, craft = sourceLines(lines, id) end
    end
    if not keep then
        if builtCount >= HELD then built, builtCount = {}, 0 end
        keep = {}
        built[id] = keep
        builtCount = builtCount + 1
    end
    keep.rev, keep.lines, keep.covers, keep.craft = rev, lines, covers, craft
    counts.built = counts.built + 1
    return lines, covers, craft
end

function TipLines.Review(key, getter, arg1, arg2)
    local peek = ns.PeekTooltipComparison
    if type(peek) ~= "function" then return nil end
    local answer = peek(key, getter, arg1, arg2, false)
    if type(answer) ~= "table" or answer.verified ~= true then return nil end
    local score, delta, spec = Core.Num(answer.score), Core.Num(answer.delta), Core.Str(answer.spec)
    if not (score and delta and spec) then return nil end
    local left = spec
    if not answer.ready then left = left .. ns.T(" 60 가정", " at 60") end
    local right = format("%.1f  %+.1f", score, delta)
    local rank = Core.Num(answer.rank)
    if rank and rank > 0 and answer.rankingComplete == true then
        right = right .. "  #" .. format("%d", ns.Text.Whole(floor(rank)))
    end
    if answer.partial then right = right .. ns.T("  일부", "  partial") end
    if delta > 0.049 then return left, right, 0.4, 1, 0.4 end
    if delta < -0.049 then return left, right, 1, 0.58, 0.53 end
    return left, right, 0.8, 0.8, 0.8
end

local function sortSpecGain(a, b)
    if a.delta ~= b.delta then return a.delta > b.delta end
    return (a.spec or "") < (b.spec or "")
end

function TipLines.MultiSpecLine(key, getter, arg1, arg2)
    local db = ns.db
    if not (db and db.tooltipMultiSpec ~= false) then return nil end
    local peek = ns.PeekTooltipComparison
    if type(peek) ~= "function" then return nil end
    local answer = peek(key, getter, arg1, arg2, true)
    if type(answer) ~= "table" or type(answer.others) ~= "table" or #answer.others == 0 then return nil end
    local picks = {}
    for i = 1, #answer.others do
        local row = answer.others[i]
        local d = row and row.best and Core.Num(row.best.delta) or nil
        if d and d > 0.5 and not row.best.blocked then
            picks[#picks + 1] = { spec = Core.Str(row.spec) or "?", delta = d }
        end
    end
    if #picks == 0 then return nil end
    table.sort(picks, sortSpecGain)
    local parts = {}
    for i = 1, math.min(2, #picks) do
        parts[i] = format("%s %+.1f", picks[i].spec, picks[i].delta)
    end
    return ns.T("다른 특성: ", "Other specs: ") .. concat(parts, " · "), 0.62, 0.86, 1.0
end

function TipLines.GroupLine(key)
    local peek = ns.PeekGroupUpgrades
    local row = type(peek) == "function" and peek(key) or nil
    if not row then return nil end
    return { row.label .. ": " .. row.text, 0.72, 0.9, 0.62 }
end

local function withGroup(lines, key)
    local group = TipLines.GroupLine(key)
    if not group then return lines end
    local out = { group }
    for i = 1, #lines do out[#out + 1] = lines[i] end
    return out
end

local function compactModeActive()
    local db = ns.db
    if not (db and db.tooltipCompact == true) then return false end
    return not (type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true)
end

local function idOf(value)
    return Core.Num(value) or tonumber(Core.Str(value) or "")
end

function ns:ItemTooltipLines(tooltip, id)
    id = idOf(id)
    if not wired or not id or not TipLines.Wanted(tooltip) then return {} end
    if not ns.Sources.IsGear(id) then return {} end
    local lines = TipLines.Lines(id)
    local left, right, r, g, b = TipLines.Review(id)
    if compactModeActive() then
        local shiftHint = ns.T(" (Shift: 상세)", " (Shift: details)")
        if left then return { { left .. "  " .. right .. shiftHint, r, g, b } } end
        if lines[1] then return { { lines[1][1] .. shiftHint, lines[1][2], lines[1][3], lines[1][4] } } end
        return {}
    end
    local out = {}
    if left then out[#out + 1] = { left .. "  " .. right, r, g, b } end
    local multi, mr, mg, mb = TipLines.MultiSpecLine(id)
    if multi then out[#out + 1] = { multi, mr, mg, mb } end
    lines = withGroup(lines, id)
    for i = 1, #lines do out[#out + 1] = lines[i] end
    return out
end

function ns:CoversItemSource(tooltip, id)
    id = idOf(id)
    if not wired or not id or not TipLines.Wanted(tooltip) then return false, false end
    if not ns.Sources.IsGear(id) then return false, false end
    local _, covers, craft = TipLines.Lines(id)
    return covers and true or false, (covers and craft) and true or false
end

local tagFont

local function smallFont()
    if tagFont then return tagFont end
    tagFont = rawget(_G, "BayzUITooltipTagFont")
    if not tagFont then
        local base = rawget(_G, "GameTooltipTextSmall") or rawget(_G, "GameTooltipText")
        if not base then return nil end
        tagFont = CreateFont("BayzUITooltipTagFont")
        tagFont:CopyFontObject(base)
        local path, _, flags = tagFont:GetFont()
        if path then tagFont:SetFont(path, 8, flags or "") end
    end
    return tagFont
end

local function restoreFonts(tooltip)
    for line, was in pairs(shrunk) do
        if was.tooltip == tooltip then
            pcall(line.SetFontObject, line, was.font)
            shrunk[line] = nil
        end
    end
end

local function shrinkTag(tooltip)
    local sizer = rawget(_G, "BayzUITooltipTagSizer")
    if type(sizer) == "table" and type(sizer.Refit) == "function" then
        pcall(sizer.Refit, tooltip)
        return
    end
    local name = tooltip:GetName()
    local ok, count = pcall(tooltip.NumLines, tooltip)
    count = ok and Core.Num(count) or nil
    if type(name) ~= "string" or not count then return end
    local line = rawget(_G, name .. "TextRight" .. count)
    if type(line) ~= "table" or type(line.SetFontObject) ~= "function" then return end
    local font = smallFont()
    if not font then return end
    local before = type(line.GetFontObject) == "function" and line:GetFontObject() or rawget(_G, "GameTooltipText")
    if not before then return end
    if not shrunk[line] then shrunk[line] = { tooltip = tooltip, font = before } end
    line:SetFontObject(font)
end

local function watch(tooltip)
    if hooked[tooltip] then return end
    hooked[tooltip] = true
    if type(tooltip.HookScript) == "function" then
        pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", function(self)
            drawn[self] = nil
            if next(shrunk) then restoreFonts(self) end
        end)
        pcall(tooltip.HookScript, tooltip, "OnHide", function(self) refills[self] = nil end)
    end
end

local function wornSlot(tooltip, link)
    if type(tooltip.GetPrimaryTooltipInfo) == "function" then
        local ok, info = pcall(tooltip.GetPrimaryTooltipInfo, tooltip)
        if ok and type(info) == "table" and Core.Str(info.getterName) == "GetInventoryItem"
            and type(info.getterArgs) == "table" then
            return Core.Str(info.getterArgs[1]), Core.Num(info.getterArgs[2])
        end
    end
    if link then
        local outfit = ns.Outfit.Worn()
        for slot, rec in pairs(outfit.items) do
            if rec.link == link then return "player", slot end
        end
    end
    return nil
end

local function itemOf(tooltip, data)
    local id, link
    if type(data) == "table" then
        id, link = Core.Num(data.id), Core.Str(data.hyperlink)
    end
    if not id or not link then
        local ok, _, shownLink, shownID = pcall(TooltipUtil.GetDisplayedItem, tooltip)
        if ok then
            id = id or Core.Num(shownID)
            link = link or Core.Str(shownLink)
        end
    end
    return id, link
end

local function blockOf(tooltip, id, link)
    local compact = compactModeActive()
    local lines = TipLines.Lines(id)
    local unit, slot = wornSlot(tooltip, link)
    local left, right, r, g, b
    local multi, mr, mg, mb
    if slot then
        left, right, r, g, b = TipLines.Review(link or id, "GetInventoryItem", unit, slot)
        if not compact then multi, mr, mg, mb = TipLines.MultiSpecLine(link or id, "GetInventoryItem", unit, slot) end
    else
        left, right, r, g, b = TipLines.Review(link or id)
        if not compact then multi, mr, mg, mb = TipLines.MultiSpecLine(link or id) end
    end
    if compact then
        local shiftHint = ns.T("  [Shift: 상세]", "  [Shift: details]")
        if left then
            return {}, left, right .. shiftHint, r, g, b, nil, nil, nil, nil, (left .. "\n" .. right .. shiftHint)
        elseif lines[1] then
            local one = { { lines[1][1] .. shiftHint, lines[1][2], lines[1][3], lines[1][4] } }
            return one, nil, nil, nil, nil, nil, nil, nil, nil, nil, one[1][1]
        end
        return {}, nil, nil, nil, nil, nil, nil, nil, nil, nil, ""
    end
    if not slot then lines = withGroup(lines, link or id) end
    local parts = { left or "", right or "", multi or "" }
    for i = 1, #lines do parts[#parts + 1] = lines[i][1] end
    return lines, left, right, r, g, b, multi, mr, mg, mb, concat(parts, "\n")
end

local function onItem(tooltip, data)
    if not wired or not TipLines.Wanted(tooltip) then return end
    if drawnElsewhere() then return end
    local id, link = itemOf(tooltip, data)
    if not id or not ns.Sources.IsGear(id) then return end
    watch(tooltip)
    if drawn[tooltip] then return end
    local lines, left, right, r, g, b, multi, mr, mg, mb, said = blockOf(tooltip, id, link)
    if #lines == 0 and not left and not multi then return end
    drawn[tooltip] = { id = id, said = said }
    tooltip:AddLine(" ")
    if left then tooltip:AddDoubleLine(left, right, 1, 0.82, 0, r, g, b) end
    if multi then tooltip:AddLine(multi, mr, mg, mb, true) end
    for i = 1, #lines do
        local line = lines[i]
        tooltip:AddLine(line[1], line[2], line[3], line[4])
    end
    tooltip:AddDoubleLine(" ", TipLines.TAG, 0, 0, 0, 0.5, 0.5, 0.5)
    shrinkTag(tooltip)
    counts.drawn = counts.drawn + 1
end

local function refill()
    if Core.InCombat() then return end
    local stale
    for tooltip, state in pairs(drawn) do
        local shown, visible = pcall(tooltip.IsShown, tooltip)
        if shown and visible and type(tooltip.RefreshData) == "function" and TipLines.Wanted(tooltip) then
            local id, link = itemOf(tooltip, nil)
            if id == state.id then
                local _, _, _, _, _, _, _, _, _, _, said = blockOf(tooltip, id, link)
                if said ~= state.said then
                    stale = stale or {}
                    stale[#stale + 1] = tooltip
                end
            end
        end
    end
    for i = 1, stale and #stale or 0 do
        local tooltip = stale[i]
        local id = drawn[tooltip] and drawn[tooltip].id
        local count = refills[tooltip]
        if not count or count.id ~= id then
            count = { id = id, n = 0 }
            refills[tooltip] = count
        end
        if id and count.n < REFILLS then
            count.n = count.n + 1
            counts.refilled = counts.refilled + 1
            pcall(tooltip.RefreshData, tooltip)
        end
    end
end

function TipLines.Compare(tooltip)
    tooltip = tooltip or rawget(_G, "GameTooltip")
    local options = ns.Options
    if options and type(options.CompareOwner) == "function" and options.CompareOwner() then return false end
    local db = ns.db
    if not ((db and db.showEquipCompare ~= false) or IsShiftKeyDown()) then return false end
    local show = rawget(_G, "GameTooltip_ShowCompareItem")
    if type(show) ~= "function" or type(tooltip) ~= "table" then return false end
    compared = pcall(show, tooltip)
    return compared
end

function TipLines.Counts()
    return { drawn = counts.drawn, built = counts.built, held = builtCount, refilled = counts.refilled }
end

local function changed()
    rev = rev + 1
    if next(drawn) then Core.Defer(REFILL, refill, 0.2) end
end

Core.Ready(function()
    if not (ns.Sources and ns.Rules and ns.Outfit) then return end
    wired = true
    for _, topic in pairs({ "sources", "ranking", "filters", "language", "catalog", "class-view", "spec", "score", "level" }) do
        Core.Listen(topic, changed)
    end
    Core.Listen("tooltip", function(_, key)
        changed()

        if key == "showEquipCompare" and compared and ns.db and ns.db.showEquipCompare == false then
            compared = false
            for _, name in pairs({ "ShoppingTooltip1", "ShoppingTooltip2" }) do
                local tip = rawget(_G, name)
                if type(tip) == "table" and type(tip.Hide) == "function" then pcall(tip.Hide, tip) end
            end
        end
    end)
    local kinds = type(Enum) == "table" and Enum.TooltipDataType or nil
    local processor = rawget(_G, "TooltipDataProcessor")
    if type(processor) == "table" and type(processor.AddTooltipPostCall) == "function" and type(kinds) == "table"
        and kinds.Item ~= nil then
        processor.AddTooltipPostCall(kinds.Item, function(tooltip, data) Core.Call(onItem, tooltip, data) end)
    end
    local modFrame = CreateFrame("Frame")
    pcall(modFrame.RegisterEvent, modFrame, "MODIFIER_STATE_CHANGED")
    modFrame:SetScript("OnEvent", function(_, _, key)
        if (key == "LSHIFT" or key == "RSHIFT") and ns.db and ns.db.tooltipCompact == true and next(drawn) then
            Core.Defer(REFILL, refill, 0.02)
        end
    end)
end)
