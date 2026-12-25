local ADDON, ns = ...

local function bzTipsOn()
    local share = _G.BayzUI_Share
    if type(share) ~= "table" or type(share.TooltipLinesOn) ~= "function" then return true end
    local ok, on = pcall(share.TooltipLinesOn)
    return not ok or on ~= false
end

if not (_G.BayzUITooltipTagSizer and (tonumber(_G.BayzUITooltipTagSizer.version) or 0) >= 4) then
    local sizer = {}
    sizer.version = 4
    _G.BayzUITooltipTagSizer = sizer
    local smallFont
    local original = setmetatable({}, { __mode = "k" })
    local function tagFont()
        if not smallFont and CreateFont then
            smallFont = _G.BayzUITooltipTagFont or CreateFont("BayzUITooltipTagFont")
            smallFont:CopyFontObject(GameTooltipTextSmall or GameTooltipText)
            local path, _, flags = smallFont:GetFont()
            if path then smallFont:SetFont(path, 8, flags) end
        end
        return smallFont
    end
    local function isTag(text)
        if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return false end
        return text:find("^BayzUI %- ") ~= nil
    end

    local function setSize(fs, font)
        if not (font and font.GetFont and fs.SetFont) then return end
        local path, size, flags = font:GetFont()
        if path and size then fs:SetFont(path, size, flags or "") end
    end
    local function fit(fs, tag)
        if not fs then return end
        if tag then
            if not original[fs] then original[fs] = fs:GetFontObject() or GameTooltipText end
            if tagFont() then
                fs:SetFontObject(smallFont)
                setSize(fs, smallFont)
            end
            fs:SetTextColor(0.5, 0.5, 0.5)
        elseif original[fs] then
            fs:SetFontObject(original[fs])
            setSize(fs, original[fs])
            original[fs] = nil
        end
    end
    function sizer.Refit(tip)
        local name = tip and tip.GetName and tip:GetName()
        if type(name) ~= "string" then return end
        local ok, count = pcall(tip.NumLines, tip)
        if not ok or type(count) ~= "number" or (issecretvalue and issecretvalue(count)) then return end
        for i = 1, count do
            local right = _G[name .. "TextRight" .. i]
            if right then fit(right, isTag(right:GetText())) end

            local left = _G[name .. "TextLeft" .. i]
            if left then fit(left, i > 1 and isTag(left:GetText())) end
        end
    end
    local function restore(tip)
        local name = tip and tip.GetName and tip:GetName()
        if type(name) ~= "string" then return end
        local rightPrefix, leftPrefix = name .. "TextRight", name .. "TextLeft"
        for fs, font in pairs(original) do
            local fsName = fs.GetName and fs:GetName()
            if type(fsName) == "string" and (fsName:find(rightPrefix, 1, true) == 1 or fsName:find(leftPrefix, 1, true) == 1) then
                fs:SetFontObject(font)
                setSize(fs, font)
                original[fs] = nil
            end
        end
    end
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2 }) do
        if tip then
            pcall(hooksecurefunc, tip, "Show", function(self) pcall(sizer.Refit, self) end)
            pcall(tip.HookScript, tip, "OnTooltipCleared", function(self) pcall(restore, self) end)
        end
    end
end
local type, pairs, ipairs, tonumber, tostring, select, pcall = type, pairs, ipairs, tonumber, tostring, select, pcall

local TooltipUpgradeAdvisor = ns.TooltipUpgradeAdvisor or {}
ns.TooltipUpgradeAdvisor = TooltipUpgradeAdvisor
local L = ns.L

local MAX_LINES = 5

local LINE_WIDTH = 64
local BREAK_SEPS = { " / ", ", ", " · ", "; ", ". " }
function TooltipUpgradeAdvisor.textWidth(s)
    local chars = select(2, s:gsub("[^\128-\191]", ""))
    local wide = select(2, s:gsub("[\224-\239]", ""))
    return chars + wide
end
function TooltipUpgradeAdvisor.splitPieces(seg, seps)
    local pieces, start, depth, i, n = {}, 1, 0, 1, #seg
    while i <= n do
        local c = seg:sub(i, i)
        if c == "(" or c == "[" then depth = depth + 1
        elseif (c == ")" or c == "]") and depth > 0 then depth = depth - 1
        elseif depth == 0 then
            for _, sep in ipairs(seps) do
                if seg:sub(i, i + #sep - 1) == sep then
                    i = i + #sep - 1
                    pieces[#pieces + 1] = seg:sub(start, i)
                    start = i + 1
                    break
                end
            end
        end
        i = i + 1
    end
    if start <= n then pieces[#pieces + 1] = seg:sub(start) end
    return pieces
end

function TooltipUpgradeAdvisor.addShort(tt, text, r, g, b, seps, contIndent)
    if type(text) ~= "string" or text == "" then return end
    contIndent = contIndent or "    "
    local width, indent = TooltipUpgradeAdvisor.textWidth, ""
    for seg in (text .. "\n"):gmatch("([^\n]*)\n") do
        local line = ""
        for _, p in ipairs(TooltipUpgradeAdvisor.splitPieces(seg, seps or BREAK_SEPS)) do
            if line ~= "" and width(line) + width(p) > LINE_WIDTH then
                tt:AddLine(indent .. (line:gsub("%s+$", "")), r, g, b, true)
                line, indent = "", contIndent
            end
            line = line .. p
        end
        line = line:gsub("%s+$", "")
        if line ~= "" then
            tt:AddLine(indent .. line, r, g, b, true)
            indent = contIndent
        end
    end
end
local addShort = TooltipUpgradeAdvisor.addShort

function ns:AddTooltipText(tt, text, r, g, b)
    addShort(tt, text, r, g, b, { ". ", ", " }, "")
end

function ns:SuppressItemTooltip(v) ns.tipSuppressed = v end

function TooltipUpgradeAdvisor.resolveItemIDFrom(tt, data)
    local entityID = data and data.id
    if issecretvalue and issecretvalue(entityID) then return nil end
    if type(entityID) == "number" then return entityID end
    if tt and TooltipUtil and TooltipUtil.GetDisplayedItem then
        local isCallOk, _, link, itemID = pcall(TooltipUtil.GetDisplayedItem, tt)
        if isCallOk and type(itemID) == "number" then return itemID end
        if isCallOk and type(link) == "string" then
            local nodeEntry = tonumber(link:match("item:(%d+)"))
            if nodeEntry then return nodeEntry end
        end
    end
    if tt and tt.GetItem then
        local isCallOk, _, link = pcall(tt.GetItem, tt)
        if isCallOk and type(link) == "string" then
            local nodeEntry = tonumber(link:match("item:(%d+)"))
            if nodeEntry then return nodeEntry end
        end
    end
end

local resolveItemInfoInstantC = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

function TooltipUpgradeAdvisor.hasGear(entityID)
    local isCallOk, _, _, _, localeTbl = pcall(resolveItemInfoInstantC, entityID)
    return isCallOk and type(localeTbl) == "string" and not (issecretvalue and issecretvalue(localeTbl))
        and ns.EQUIP_LOCS and ns.EQUIP_LOCS[localeTbl] and true or false
end

function ns:AddEstimateLines(tt, entityID)
    if not TooltipUpgradeAdvisor.hasGear(entityID) then return false end
    local est = entityID and ns:EstimateSource(entityID)
    if not est then return false end
    addShort(tt, L["추정 획득처: "] .. est.long, 0.75, 0.75, 0.75)
    if est.wide then
        tt:AddLine(string.format(L["(번호대 #%d 근처 아이템들이 모두 이 종류 · 구체적인 곳은 모름)"], est.near), 0.55, 0.55, 0.55, true)
    else
        tt:AddLine(string.format(L["(번호가 가까운 아이템 #%d 기준%s)"], est.near, est.sure and L[", 앞뒤 모두 같은 곳"] or ""), 0.55, 0.55, 0.55, true)
    end
    return true
end

local ALLOWED_TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }
function TooltipUpgradeAdvisor.isAllowedTooltip(tt)
    if type(tt) ~= "table" then return false end
    for _, name in ipairs(ALLOWED_TOOLTIPS) do
        if _G[name] == tt then return true end
    end
    return false
end

ns.EQUIP_COMPARE_OWNER = "BayzUI-Tooltip"
function ns:IsAddOnLoadedSafe(name)
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    if type(isLoaded) ~= "function" then return false end
    local ok, loadedOrLoading, loaded = pcall(isLoaded, name)
    return ok and (loadedOrLoading or loaded) and true or false
end

function ns:EquipCompareOwned()
    if not ns:IsAddOnLoadedSafe(ns.EQUIP_COMPARE_OWNER) then return false end
    local tip = _G.BayzUI_Tooltip
    return type(tip) == "table" and type(tip.SyncEquipCompare) == "function"
end
function ns:ShowRowComparison(tt)
    if ns:EquipCompareOwned() then return end
    if (ns.db and ns.db.showEquipCompare ~= false) or (IsShiftKeyDown and IsShiftKeyDown()) then
        if GameTooltip_ShowCompareItem then pcall(GameTooltip_ShowCompareItem, tt or GameTooltip) end
    end
end

function TooltipUpgradeAdvisor.tooltipWanted(tt)
    if not ns.db or ns.db.itemTooltip == false or not bzTipsOn() then return false end
    if not TooltipUpgradeAdvisor.isAllowedTooltip(tt) then return false end
    if tt == GameTooltip then
        if ns.tipSuppressed then return false end
        local okO, ownerFrame = pcall(tt.GetOwner, tt)
        if okO and type(ownerFrame) == "table" and ownerFrame.bgfRow then return false end
    end
    return true
end

function TooltipUpgradeAdvisor.hasRealSource(recordItem)
    for _, stateFlag in ipairs(recordItem and recordItem.src or {}) do
        if stateFlag.kind ~= "unknown" and ns.IsContentSourceAvailable(stateFlag) then return true end
    end
    return false
end

function TooltipUpgradeAdvisor.showsGameSource(entityID, recordItem)
    local engine = ns.GearScoringEngine
    if not (engine and engine.gameSource and engine.gameSource(entityID)) then return false end
    if recordItem then return true end
    return entityID >= 200000 and TooltipUpgradeAdvisor.hasGear(entityID) and not ns:EstimateSource(entityID)
end

function TooltipUpgradeAdvisor.tooltipAddonHasSource(entityID)
    local etRef = _G.BayzUI_Tooltip
    if type(etRef) ~= "table" or not (etRef.db and etRef.db.item and etRef.db.item.showSourceInfo ~= false) then
        return false
    end
    if (etRef.ItemSourceDB and etRef.ItemSourceDB[entityID]) or (etRef.CraftedItemDB and etRef.CraftedItemDB[entityID]) then
        return true
    end
    local share = _G.BayzUI_Share
    if type(share) == "table" and type(share.ItemSourceLines) == "function" and share.itemLinesBy == "BayzUI-Tooltip" then
        local ok, lines = pcall(share.ItemSourceLines, entityID)
        if ok and type(lines) == "table" and #lines > 0 then return true end
    end
    return false
end

function ns:CoversItemSource(tt, entityID)
    entityID = tonumber(entityID)
    if not entityID or not TooltipUpgradeAdvisor.tooltipWanted(tt) then return false, false end
    if ns.indexState ~= "done" or not ns.index then return false, false end
    if TooltipUpgradeAdvisor.tooltipAddonHasSource(entityID) then return false, false end
    local recordItem = ns.index[entityID]
    if not TooltipUpgradeAdvisor.hasRealSource(recordItem) then

        return TooltipUpgradeAdvisor.showsGameSource(entityID, recordItem), false
    end
    local craft = false
    for _, stateFlag in ipairs(recordItem.src) do
        if stateFlag.kind == "craft" then craft = ns.CraftData and ns.CraftData.info and ns.CraftData.info[entityID] ~= nil; break end
    end
    return true, craft and true or false
end

function TooltipUpgradeAdvisor.appendEntry(tt, entityID)
    if not TooltipUpgradeAdvisor.tooltipWanted(tt) then return end
    return TooltipUpgradeAdvisor.writeEntry(tt, entityID)
end

function ns:ItemTooltipLines(tt, entityID)
    entityID = tonumber(entityID)
    if not entityID or not TooltipUpgradeAdvisor.tooltipWanted(tt) then return {} end
    local lines = {}
    local collector = {
        AddLine = function(_, text, r, g, b)
            if type(text) == "string" and text ~= " " and text ~= "" then
                lines[#lines + 1] = { text, r or 1, g or 1, b or 1 }
            end
        end,
    }
    local ok = pcall(TooltipUpgradeAdvisor.writeEntry, collector, entityID)
    return ok and lines or {}
end

function TooltipUpgradeAdvisor.linesDrawnElsewhere()
    return ns.tooltipLinesBy ~= nil and ns:IsAddOnLoadedSafe(ns.tooltipLinesBy)
end

function TooltipUpgradeAdvisor.writeEntry(tt, entityID)
    if ns.indexState ~= "done" or not ns.index then

        if ns.indexState == "idle" and not (InCombatLockdown and InCombatLockdown())
            and TooltipUpgradeAdvisor.hasGear(entityID) then ns:EnsureIndex() end
        return
    end

    if ns.MergeStaleSharedSources then ns:MergeStaleSharedSources() end
    local recordItem = ns.index[entityID]

    if recordItem and ns.MaybeRankBis then ns:MaybeRankBis() end

    local etHasSource = TooltipUpgradeAdvisor.tooltipAddonHasSource(entityID)
    if not recordItem then

        if etHasSource or entityID < 200000 or not TooltipUpgradeAdvisor.hasGear(entityID) then return end
        local est = ns:EstimateSource(entityID)
        if not est then

            local engine = ns.GearScoringEngine
            local gameText = engine and engine.gameSource and engine.gameSource(entityID)
            if not gameText then return end
            tt:AddLine(" ")
            addShort(tt, string.format(L["획득처: %s (Forever 신규 아이템)"], gameText), 0.75, 0.75, 0.75)
            return
        end
        tt:AddLine(" ")
        ns:AddEstimateLines(tt, entityID)
        return
    end

    local bisLines = {}
    if ns.GetBestInSlotRank and ns.GetSpecList then
        for siVal, spec in ipairs(ns:GetSpecList()) do
            local rowEntry = ns:GetBestInSlotRank(siVal, entityID)
            if rowEntry == 2 then
                bisLines[#bisLines + 1] = { "[BiS] " .. (spec.name or ""), 1, 0.82, 0 }
            elseif rowEntry == 1 then
                bisLines[#bisLines + 1] = { L["BiS 대안: "] .. (spec.name or ""), 0.9, 0.8, 0.4 }
            end
        end
    end

    if etHasSource then
        for _, blVal in ipairs(bisLines) do
            tt:AddLine(blVal[1], blVal[2], blVal[3], blVal[4])
        end
        return
    end

    tt:AddLine(" ")
    for _, blVal in ipairs(bisLines) do
        tt:AddLine(blVal[1], blVal[2], blVal[3], blVal[4])
    end
    local shown, grandTotal = 0, 0
    local onlyUnknown = true
    local craftShown = false
    for _, stateFlag in ipairs(recordItem.src) do
        if ns.IsContentSourceAvailable(stateFlag) then
            grandTotal = grandTotal + 1
            if stateFlag.kind ~= "unknown" then onlyUnknown = false end
            if shown < MAX_LINES then
                shown = shown + 1
                local displayText = ns:FormatDetailedDropSource(stateFlag)
                if stateFlag.kind == "craft" then
                    tt:AddLine(displayText, 0.4, 0.8, 1)
                    if not craftShown then
                        craftShown = true
                        for _, lnVal in ipairs(ns:CraftDetailLines(entityID) or {}) do addShort(tt, lnVal, 0.7, 0.85, 1) end
                    end
                elseif stateFlag.kind == "quest" then addShort(tt, displayText, 1, 0.8, 0.3, { " · " })
                elseif stateFlag.kind == "vendor" then addShort(tt, displayText, 0.6, 1, 0.6)
                else tt:AddLine(displayText, 0.85, 0.85, 0.85) end
            end
        end
    end
    if grandTotal > shown then tt:AddLine(string.format(L["... 외 %d곳"], grandTotal - shown), 0.6, 0.6, 0.6) end
    if grandTotal == 0 then tt:AddLine(L["획득처 정보 없음"], 0.6, 0.6, 0.6) end

    if onlyUnknown and (#recordItem.src == 0 or grandTotal > 0) then
        ns:AddEstimateLines(tt, entityID)
    end
end

local TAG_TITLE = "BayzUI - Best Gear"
local taggedTooltips = setmetatable({}, { __mode = "k" })
local tagClearHooked = setmetatable({}, { __mode = "k" })
function TooltipUpgradeAdvisor.lineCount(tt)
    if type(tt) ~= "table" or type(tt.NumLines) ~= "function" then return nil end
    local ok, n = pcall(tt.NumLines, tt)
    if not ok or (issecretvalue and issecretvalue(n)) or type(n) ~= "number" then return nil end
    return n
end
function TooltipUpgradeAdvisor.tagTooltip(tt)
    if type(tt) ~= "table" or taggedTooltips[tt] or type(tt.AddDoubleLine) ~= "function" then return end
    if not tagClearHooked[tt] and type(tt.HookScript) == "function" then
        tagClearHooked[tt] = true
        pcall(tt.HookScript, tt, "OnTooltipCleared", function(self) taggedTooltips[self] = nil end)
    end
    taggedTooltips[tt] = true
    tt:AddDoubleLine(" ", TAG_TITLE, 0, 0, 0, 0.5, 0.5, 0.5)
end

local errShown = false
function TooltipUpgradeAdvisor.handleTooltipItemDisplayed(tt, data)
    local isCallOk, errorObj = pcall(function()
        local entityID = TooltipUpgradeAdvisor.resolveItemIDFrom(tt, data)
        if not entityID then return end
        if TooltipUpgradeAdvisor.linesDrawnElsewhere() then return end
        local linesBefore = TooltipUpgradeAdvisor.lineCount(tt)
        TooltipUpgradeAdvisor.appendEntry(tt, entityID)
        local linesAfter = TooltipUpgradeAdvisor.lineCount(tt)
        if linesBefore and linesAfter and linesAfter > linesBefore then TooltipUpgradeAdvisor.tagTooltip(tt) end
    end)
    if not isCallOk and not errShown and ns.db and ns.db.tipDebug then
        errShown = true
        print("|cff33ccffBayzUI - Best Gear|r tooltip error: " .. tostring(errorObj))
    end
    return isCallOk
end

function ns:PrintTooltipDiagnostics()
    local platformHelper = function(t) print("|cff33ccffBGF tip|r " .. t) end
    platformHelper("TooltipDataProcessor=" .. tostring(TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and true or false)
        .. " option=" .. tostring(ns.db and ns.db.itemTooltip) .. " index=" .. tostring(ns.indexState))
    local isCallOk, entityID = pcall(TooltipUpgradeAdvisor.resolveItemIDFrom, GameTooltip, nil)
    entityID = isCallOk and entityID or nil
    platformHelper("hover item=" .. tostring(entityID) .. " inData=" .. tostring(entityID and ns.index and ns.index[entityID] and true or false)
        .. " hookCalls=" .. tostring(ns.tipCalls or 0))
    if ns.db then ns.db.tipDebug = true end
    errShown = false
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
        if not TooltipUpgradeAdvisor.isAllowedTooltip(tt) then return end
        ns.tipCalls = (ns.tipCalls or 0) + 1

        if tt and tt.AddLine then TooltipUpgradeAdvisor.handleTooltipItemDisplayed(tt, data) end
    end)
else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2, ItemRefShoppingTooltip1, ItemRefShoppingTooltip2 }) do
        if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", function(self) TooltipUpgradeAdvisor.handleTooltipItemDisplayed(self, nil) end) end
    end
end

ns._TooltipAdd = TooltipUpgradeAdvisor.appendEntry

TooltipUpgradeAdvisor.PrintTooltipDiagnostics = ns.PrintTooltipDiagnostics
