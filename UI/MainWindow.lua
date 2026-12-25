local ADDON, ns = ...
local type, pairs, ipairs, tonumber, tostring, select, pcall = type, pairs, ipairs, tonumber, tostring, select, pcall

local MainGearAdvisorWindow = ns.MainGearAdvisorWindow or {}
ns.MainGearAdvisorWindow = MainGearAdvisorWindow
local L = ns.L

local FRAME_H = 604
local MIN_FRAME_W = 800
local COL_MIN_W = 236
local SIDE_PAD = 56
local ROW_H, HEADER_H = 62, 32

local rowWidgets, headerPool, colHeaders, dividers, hbtns = {}, {}, {}, {}, {}
local progress, filterMenu
local containerFrame, scrollFrame, child, statusRegion, titleText
local nCols, colW, frameW = 1, 400, MIN_FRAME_W

local EN_CLASS = { WARRIOR="Warrior", PALADIN="Paladin", HUNTER="Hunter", ROGUE="Rogue", PRIEST="Priest", SHAMAN="Shaman", MAGE="Mage", WARLOCK="Warlock", DRUID="Druid" }
function ns:ClassLabel(class)
    if L["요구 레벨"] ~= "요구 레벨" and EN_CLASS[class] then return EN_CLASS[class] end
    local resolvedValue = LOCALIZED_CLASS_NAMES_MALE
    if resolvedValue and resolvedValue[class] and class ~= select(2, UnitClass("player")) then return resolvedValue[class] end
    return UnitClass("player")
end

function MainGearAdvisorWindow.resolveSolidBG(f)
    if ns.Skin and f.__bzSkinWindow then return end
    local resolvedValue = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    resolvedValue:SetColorTexture(0.071, 0.094, 0.122, 1)
    resolvedValue:SetPoint("TOPLEFT", 3, -3)
    resolvedValue:SetPoint("BOTTOMRIGHT", -3, 3)
    f.solidBG = resolvedValue
end
ns.ApplySolidBackdrop = MainGearAdvisorWindow.resolveSolidBG

function ns.ConfigureScrollWheelStep(sf, step)
    if not sf or not sf.SetScript then return end
    local statusBar = sf.ScrollBar or (sf.GetName and sf:GetName() and _G[sf:GetName() .. "ScrollBar"])
    if statusBar then statusBar.scrollStep = step end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local entryValue = (self:GetVerticalScroll() or 0) - delta * step * (IsShiftKeyDown and IsShiftKeyDown() and 4 or 1)
        if entryValue < 0 then entryValue = 0 elseif entryValue > range then entryValue = range end
        self:SetVerticalScroll(entryValue)
    end)
end

function ns.ApplyWindowTheme(f)
    ns.UIKit:ApplyBackdrop(f, 1, 1)
    f:SetBackdropColor(0.071, 0.094, 0.122, 0.96)
    f:SetBackdropBorderColor(0.204, 0.298, 0.357, 1)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.945, 0.741, 0.341, 0.90)
    line:SetPoint("TOPLEFT", 1, -1)
    line:SetPoint("TOPRIGHT", -1, -1)
    line:SetHeight(2)
    if ns.Skin then ns.Skin.Window(f) end
    if ns.Skin then ns.Skin.Rule(line) end
end

function ns.CreateStyledButton(parent, w, h, text, isAccent, onClick)
    local buttonWidget = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    buttonWidget:SetSize(w, h)
    if buttonWidget.SetBackdrop then
        ns.UIKit:ApplyBackdrop(buttonWidget, 1, 1)
        if ns.Skin then ns.Skin.Button(buttonWidget, isAccent and "gold") end
    end
    local function applyNormalButtonLook()
        if not buttonWidget.SetBackdropColor then return end
        if isAccent then
            buttonWidget:SetBackdropColor(0.23, 0.19, 0.11, 0.96)
            buttonWidget:SetBackdropBorderColor(0.945, 0.741, 0.341, 1.00)
        else
            buttonWidget:SetBackdropColor(0.114, 0.157, 0.192, 0.96)
            buttonWidget:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
        end
    end
    applyNormalButtonLook()
    buttonWidget.normalStyle = applyNormalButtonLook
    local formatLocalizedLabel = buttonWidget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    formatLocalizedLabel:SetPoint("CENTER")
    if isAccent then
        formatLocalizedLabel:SetTextColor(0.945, 0.741, 0.341, 1.00)
    else
        formatLocalizedLabel:SetTextColor(0.929, 0.957, 0.969, 1.00)
    end
    formatLocalizedLabel:SetText(text or "")
    ns.UIKit:FitFontString(formatLocalizedLabel, w - 8, 1)
    buttonWidget.label = formatLocalizedLabel

    function buttonWidget:SetText(txt)
        formatLocalizedLabel:SetText(txt or "")
        ns.UIKit:FitFontString(formatLocalizedLabel, self:GetWidth() - 8, 1)
    end
    function buttonWidget:GetText() return formatLocalizedLabel:GetText() end
    function buttonWidget:GetFontString() return formatLocalizedLabel end
    buttonWidget:HookScript("OnEnter", function()
        if buttonWidget.SetBackdropColor then
            buttonWidget:SetBackdropColor(0.20, 0.25, 0.30, 1)
            buttonWidget:SetBackdropBorderColor(0.945, 0.741, 0.341, 1.00)
        end
    end)
    buttonWidget:HookScript("OnLeave", applyNormalButtonLook)
    buttonWidget:SetScript("OnMouseDown", function() formatLocalizedLabel:SetPoint("CENTER", 1, -1) end)
    buttonWidget:SetScript("OnMouseUp", function() formatLocalizedLabel:SetPoint("CENTER", 0, 0) end)
    if onClick then buttonWidget:SetScript("OnClick", onClick) end
    return buttonWidget
end

function ns.CreateStyledEditBox(parent, w, h)
    local recordEntry = CreateFrame("EditBox", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    recordEntry:SetSize(w, h)
    recordEntry:SetFontObject(ChatFontNormal)
    recordEntry:SetTextInsets(6, 6, 0, 0)
    recordEntry:SetAutoFocus(false)
    if recordEntry.SetBackdrop then
        ns.UIKit:ApplyBackdrop(recordEntry, 1, 1)
        recordEntry:SetBackdropColor(0.047, 0.067, 0.086, 0.96)
        recordEntry:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
        if ns.Skin then ns.Skin.Input(recordEntry) end
    end
    recordEntry:HookScript("OnEditFocusGained", function(self)
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(0.945, 0.741, 0.341, 1.00)
        end
    end)
    recordEntry:HookScript("OnEditFocusLost", function(self)
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(0.204, 0.298, 0.357, 1.00)
        end
    end)
    return recordEntry
end

function MainGearAdvisorWindow.formatColorAsHexCode(c) return c and format("|cff%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) or "|cffffffff" end

function MainGearAdvisorWindow.resolveRoleColor(name)
    if name:find("탱") or name:find("Tank") then return 0.45, 0.74, 1 end
    if name:find("힐") or name:find("Heal") then return 0.376, 0.808, 0.639 end
    return 0.945, 0.741, 0.341
end

function MainGearAdvisorWindow.addRowLines(tip, row)

    tip:AddLine(" ")
    if row.worn or row.relic then
        local note = row.worn and L["지금 착용 중인 장비입니다."] or L["성물은 주문 효과가 역할에 맞는 순서로 표시합니다."]
        tip:AddLine(note, 0.294, 0.784, 0.910, true)
        if _G.SlashCmdList and _G.SlashCmdList.BAYZUIMAPFINDER then
            tip:AddLine(L["우클릭: 지도에서 획득처 찾기"], 0.294, 0.784, 0.910)
        end
        return
    end
    if row.compareNote then
        tip:AddLine(row.compareNote, 0.8, 0.85, 0.95, true)
    end
    if not row.comparable then

    elseif row.baseIlvl then
        tip:AddLine(L["현재 착용 장비 아이템 레벨: "] .. row.baseIlvl, 0.7, 0.7, 0.7)
    else
        tip:AddLine(L["현재 이 슬롯: 비어 있음"], 0.7, 0.7, 0.7)
    end
    if row.comparable and not row.compareNote and row.weights and row.link and ns.FormatStatComparisonDelta then
        local okD, txt = pcall(ns.FormatStatComparisonDelta, row.link, row.baseLink, row.weights, 4)
        if okD and txt and txt ~= "" then

            local parts = {}
            for part in txt:gmatch("[^,]+") do parts[#parts + 1] = (part:gsub("^%s+", "")) end
            tip:AddLine(format(L["현재 장비 대비: %s"], table.concat(parts, ", ", 1, math.min(2, #parts))), 0.6, 0.8, 1, true)
            if #parts > 2 then tip:AddLine("    " .. table.concat(parts, ", ", 3), 0.6, 0.8, 1) end
        end
    end
    if row.score and row.comparable then
        tip:AddLine(format(L["추정 점수: 이 아이템 %.1f / 착용 중 %.1f"], row.score, row.baseScore or 0), 0.6, 0.9, 0.6)
        tip:AddLine(L["표시된 %는 추정 점수 변화입니다."], 0.65, 0.72, 0.8)
    end
    if _G.SlashCmdList and _G.SlashCmdList.BAYZUIMAPFINDER then
        tip:AddLine(L["우클릭: 지도에서 획득처 찾기"], 0.294, 0.784, 0.910)
    end
end

local rowPostCall
function MainGearAdvisorWindow.hookRowLines()
    if rowPostCall ~= nil then return rowPostCall end
    rowPostCall = false
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        local ok = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tip, data)
            if tip ~= GameTooltip then return end
            local okOwner, owner = pcall(tip.GetOwner, tip)
            if not okOwner or type(owner) ~= "table" or not owner.isGearRow or not owner.link then return end
            local itemID = type(data) == "table" and data.id
            if itemID and not (issecretvalue and issecretvalue(itemID)) and owner.id and itemID ~= owner.id then return end
            pcall(MainGearAdvisorWindow.addRowLines, tip, owner)
        end)
        rowPostCall = ok and true or false
    end
    return rowPostCall
end

function MainGearAdvisorWindow.buildRow(i)
    local rowEntry = CreateFrame("Button", nil, child)
    rowEntry:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    rowEntry.icon = rowEntry:CreateTexture(nil, "ARTWORK")
    rowEntry.bg = rowEntry:CreateTexture(nil, "BACKGROUND")
    rowEntry.bg:SetPoint("TOPLEFT", 0, 0); rowEntry.bg:SetPoint("BOTTOMRIGHT", 0, 4)
    rowEntry.bg:SetColorTexture(0.114, 0.157, 0.192, 0.95)
    rowEntry.accent = rowEntry:CreateTexture(nil, "ARTWORK")
    rowEntry.accent:SetPoint("TOPLEFT", 0, 0); rowEntry.accent:SetPoint("BOTTOMLEFT", 0, 4)
    rowEntry.accent:SetWidth(2)
    rowEntry.icon:SetSize(34, 34)
    rowEntry.icon:SetPoint("TOPLEFT", 8, -8)
    rowEntry.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    rowEntry.name = rowEntry:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rowEntry.name:SetPoint("TOPLEFT", rowEntry.icon, "TOPRIGHT", 8, 0)
    rowEntry.name:SetPoint("TOPRIGHT", rowEntry, "TOPRIGHT", -8, -8)
    rowEntry.name:SetJustifyH("LEFT")
    rowEntry.name:SetWordWrap(false)
    rowEntry.sub = rowEntry:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rowEntry.sub:SetPoint("TOPLEFT", rowEntry.name, "BOTTOMLEFT", 0, -4)
    rowEntry.sub:SetPoint("TOPRIGHT", rowEntry.name, "BOTTOMRIGHT", 0, -4)
    rowEntry.sub:SetJustifyH("LEFT")
    rowEntry.sub:SetWordWrap(false)
    rowEntry.source = rowEntry:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rowEntry.source:SetPoint("TOPLEFT", rowEntry.sub, "BOTTOMLEFT", 0, -4)
    rowEntry.source:SetPoint("TOPRIGHT", rowEntry.sub, "BOTTOMRIGHT", 0, -4)
    rowEntry.source:SetJustifyH("LEFT")
    rowEntry.source:SetWordWrap(false)
    rowEntry.hl = rowEntry:CreateTexture(nil, "HIGHLIGHT")
    rowEntry.hl:SetAllPoints()
    rowEntry.hl:SetColorTexture(1, 1, 1, 0.08)
    rowEntry.isGearRow = true
    rowEntry:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")

        local viaPostCall = MainGearAdvisorWindow.hookRowLines()
        GameTooltip:SetHyperlink(self.link)
        if not viaPostCall then MainGearAdvisorWindow.addRowLines(GameTooltip, self) end
        GameTooltip:Show()
        ns:ShowRowComparison(GameTooltip)
    end)
    rowEntry:SetScript("OnLeave", function()
        GameTooltip:Hide()
        if ShoppingTooltip1 then ShoppingTooltip1:Hide() end
        if ShoppingTooltip2 then ShoppingTooltip2:Hide() end
    end)
    rowEntry:SetScript("OnClick", function(self, button)
        if not self.link then return end
        if button == "RightButton" then
            if ns.OpenInMapFinder then
                ns:OpenInMapFinder(self.id, self.rec, self.link)
            end
            return
        end
        if IsModifiedClick("CHATLINK") then
            local ins = ChatEdit_InsertLink or (ChatFrameUtil and ChatFrameUtil.InsertLink)
            if ins then ins(self.link) end
        elseif IsModifiedClick("DRESSUP") and not (ns.GamePad and ns.GamePad.IsActive and ns.GamePad.IsActive()) then

            local dress = DressUpItemLink or (C_Item and C_Item.DressUpItemLink)
            if dress then dress(self.link) end
        end
    end)
    rowWidgets[i] = rowEntry
    return rowEntry
end

function MainGearAdvisorWindow.buildHeader(i)
    local h = child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetJustifyH("LEFT")
    headerPool[i] = h
    return h
end

function MainGearAdvisorWindow.buildSlotHeader(i)
    local buttonWidget = CreateFrame("Button", nil, child)
    buttonWidget:RegisterForClicks("LeftButtonUp")
    buttonWidget.bg = buttonWidget:CreateTexture(nil, "BACKGROUND")
    buttonWidget.bg:SetAllPoints()
    buttonWidget.bg:SetColorTexture(0.114, 0.157, 0.192, 0.96)
    buttonWidget.highlight = buttonWidget:CreateTexture(nil, "HIGHLIGHT")
    buttonWidget.highlight:SetAllPoints()
    buttonWidget.highlight:SetColorTexture(0.945, 0.741, 0.341, 0.18)
    buttonWidget.indicator = buttonWidget:CreateTexture(nil, "ARTWORK")
    buttonWidget.indicator:SetSize(18, 18)
    buttonWidget.indicator:SetPoint("LEFT", 6, 0)
    buttonWidget.action = buttonWidget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    buttonWidget.action:SetPoint("RIGHT", -10, 0)
    buttonWidget.action:SetWidth(70)
    buttonWidget.action:SetJustifyH("RIGHT")
    buttonWidget.label = buttonWidget:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    buttonWidget.label:SetPoint("LEFT", buttonWidget.indicator, "RIGHT", 6, 0)
    buttonWidget.label:SetPoint("RIGHT", buttonWidget.action, "LEFT", -10, 0)
    buttonWidget.label:SetJustifyH("LEFT")
    buttonWidget.label:SetWordWrap(false)
    buttonWidget.label:SetTextColor(0.945, 0.741, 0.341)
    buttonWidget:SetScript("OnClick", function(btn)
        if not btn.key or not ns.db then return end
        ns.db.collapsed = ns.db.collapsed or {}
        ns.db.collapsed[btn.key] = not ns.db.collapsed[btn.key] or nil
        ns:UpdateUI()
    end)
    buttonWidget:SetScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["클릭하면 이 슬롯을 접거나 펼칩니다."], 1, 1, 1)
        GameTooltip:Show()
    end)
    buttonWidget:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hbtns[i] = buttonWidget
    return buttonWidget
end

local function attachHoverTooltip(btn, title, text)
    btn:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(title, 1, 1, 1)
        if text then ns:AddTooltipText(GameTooltip, text, 0.8, 0.8, 0.8) end
        GameTooltip:Show()
    end)
    btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function MainGearAdvisorWindow.buildFilterMenu(parent, button, template)
    local menu = CreateFrame("Frame", nil, parent, template)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(parent:GetFrameLevel() + 30)
    menu:SetClampedToScreen(true)
    menu:SetSize(682, 364)
    menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    menu:EnableMouse(true)
    ns.ApplyWindowTheme(menu)
    MainGearAdvisorWindow.resolveSolidBG(menu)
    menu:Hide()

    local left, middle, right = 14, 238, 462
    local refreshers = {}
    local function label(x, y, text, font, width)
        local fs = menu:CreateFontString(nil, "OVERLAY", font)
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text)
        ns.UIKit:FitFontString(fs, width, 1)
        return fs
    end
    local function heading(x, y, text)
        label(x, y, text, "GameFontNormalSmall", 200)
        local line = menu:CreateTexture(nil, "ARTWORK")
        line:SetPoint("TOPLEFT", x, y - 15)
        line:SetSize(206, 1)
        line:SetColorTexture(0.204, 0.298, 0.357, 0.9)
    end
    local function checkbox(x, y, width, text, read, write, tip, enabled)
        local check = CreateFrame("CheckButton", nil, menu, "UICheckButtonTemplate")
        if ns.Skin then ns.Skin.Check(check) end
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", x, y)
        local fs = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", check, "RIGHT", 3, 0)
        fs:SetText(text)
        ns.UIKit:FitFontString(fs, width, 1)

        local labelWidth = math.min(width, fs:GetStringWidth() or width)
        check:SetHitRectInsets(0, -math.ceil(labelWidth) - 3, 0, 0)
        if tip then attachHoverTooltip(check, text, tip) end
        refreshers[#refreshers + 1] = function()
            local available = not enabled or enabled()
            check:SetChecked(available and read())
            if available then
                check:Enable()
                fs:SetTextColor(0.929, 0.957, 0.969)
            else
                check:Disable()
                fs:SetTextColor(0.655, 0.725, 0.773)
            end
        end
        check:SetScript("OnClick", function(self)
            write(self:GetChecked() and true or false)
            menu:RefreshValues()
        end)
    end
    local function option(x, y, text, key, tip, shared)
        checkbox(x, y, 180, text, function() return ns.db[key] end, function(checked)
            ns.db[key] = checked
            if shared then ns:RefreshGearFilters() else ns:Refresh(true) end
        end, tip)
    end
    local function stepper(x, y, text, key, minimum, maximum, step, valueText, tip)
        label(x, y - 5, text, "GameFontHighlightSmall", 100)
        local value = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        local function stepButton(offset, symbol, direction)
            local btn = ns.CreateStyledButton(menu, 22, 20, symbol, false, function()
                local current = ns.db[key] or minimum
                local nextValue = math.floor(current / step + direction + 0.5) * step
                ns.db[key] = math.max(minimum, math.min(maximum, nextValue))
                menu:RefreshValues()
                ns:Refresh(true)
            end)
            btn:SetPoint("TOPLEFT", x + offset, y)
            if tip then attachHoverTooltip(btn, text, tip) end
            return btn
        end
        local minus = stepButton(104, "-", -1)
        stepButton(174, "+", 1)
        value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
        value:SetWidth(44)
        value:SetJustifyH("CENTER")
        refreshers[#refreshers + 1] = function()
            value:SetText(valueText(ns.db[key] or minimum))
        end
    end

    heading(left, -12, L["요구 레벨"])
    local rangeDirty = false
    local function levelInput()
        local input = ns.CreateStyledEditBox(menu, 36, 22)
        input:SetTextInsets(2, 2, 0, 0)
        input:SetNumeric(true)
        input:SetMaxLetters(2)
        input:SetJustifyH("CENTER")
        input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        input:SetScript("OnTextChanged", function(_, userInput)
            if userInput then rangeDirty = true end
        end)
        attachHoverTooltip(input, L["요구 레벨"], L["최소~최대 요구 레벨을 입력하고 Enter를 누르면 다시 계산합니다. Tab으로 칸을 옮깁니다."])
        return input
    end
    local minEdit, maxEdit = levelInput(), levelInput()
    minEdit:SetPoint("TOPLEFT", left, -34)
    local tilde = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tilde:SetPoint("LEFT", minEdit, "RIGHT", 6, 0)
    tilde:SetText("~")
    maxEdit:SetPoint("LEFT", tilde, "RIGHT", 6, 0)
    minEdit:SetScript("OnTabPressed", function() maxEdit:SetFocus() end)
    maxEdit:SetScript("OnTabPressed", function() minEdit:SetFocus() end)

    refreshers[#refreshers + 1] = function()
        if rangeDirty then return end
        local minimum, maximum = ns:GetLevelFilterRange()
        if minEdit:GetText() ~= tostring(minimum) then minEdit:SetText(tostring(minimum)) end
        if maxEdit:GetText() ~= tostring(maximum) then maxEdit:SetText(tostring(maximum)) end
    end
    local function refreshRange()
        rangeDirty = false
        minEdit:ClearFocus()
        maxEdit:ClearFocus()
        menu:RefreshValues()
        ns:ForceRefresh()
    end
    local function applyRange()
        ns:SetLevelFilterRange(minEdit:GetText(), maxEdit:GetText())
        refreshRange()
    end
    minEdit:SetScript("OnEnterPressed", applyRange)
    maxEdit:SetScript("OnEnterPressed", applyRange)

    local apply = ns.CreateStyledButton(menu, 70, 22, L["검색"], true, applyRange)
    apply:SetPoint("LEFT", maxEdit, "RIGHT", 6, 0)
    attachHoverTooltip(apply, L["검색 / 새로고침"], L["입력한 요구 레벨 범위로, 현재 착용 중인 장비 기준으로 다시 계산합니다."])
    local auto = ns.CreateStyledButton(menu, 106, 22, L["자동(현재-10)"], false, function()
        ns:ResetLevelFilterRange()
        refreshRange()
    end)
    auto:SetPoint("LEFT", apply, "RIGHT", 6, 0)
    attachHoverTooltip(auto, L["자동 범위"], L["현재 레벨 -10 ~ 현재 레벨로 되돌립니다. 레벨업하면 같이 올라갑니다."])

    heading(left, -70, L["조건"])
    option(left, -88, L["업그레이드만"], "upgradeOnly", L["현재 착용 장비보다 점수가 높은 것만 보여줍니다."])
    option(left, -110, L["출처가 확인된 것만"], "sourcedOnly", L["던전·제작·퀘스트 등 획득처가 확인된 아이템만 보여줍니다. 출처를 알 수 없는 신규 아이템과 저확률 월드 드랍은 제외됩니다."])
    option(left, -132, L["다른 직업 전용 숨김"], "classFilter", L["툴팁에 직업 제한이 있고 내 직업이 아니면 제외합니다."])
    option(left, -154, L["몹 레벨 제한 (범위+8)"], "mobCut", L["출처 몬스터의 레벨이 요구 레벨 상한+8을 넘으면 제외합니다."])

    heading(left, -188, L["방어구 재질"])
    for material, text in ipairs({ L["천"], L["가죽"], L["사슬"], L["판금"] }) do
        local col, row = (material - 1) % 2, math.floor((material - 1) / 2)
        checkbox(left + col * 102, -206 - row * 22, 74, text,
            function() return ns:GetArmorMaterialEnabled(material) end,
            function(checked) ns:SetArmorMaterialEnabled(material, checked) end,
            nil, function() return material <= ns:GetWearableArmorMaterial() end)
    end

    heading(left, -266, L["등급"])
    local qualities = {
        { L["하급"], "|cff9d9d9d" }, { L["일반"], "|cffffffff" }, { L["고급"], "|cff1eff00" },
        { L["희귀"], "|cff0070dd" }, { L["영웅"], "|cffa335ee" }, { L["전설"], "|cffff8000" },
    }
    for i, style in ipairs(qualities) do
        local quality = i - 1
        local col, row = quality % 3, math.floor(quality / 3)
        checkbox(left + col * 70, -284 - row * 22, 45, style[2] .. style[1] .. "|r",
            function() return ns.db.qual[quality] end,
            function(checked)
                ns.db.qual[quality] = checked and true or nil
                ns:Refresh(true)
            end)
    end

    heading(middle, -70, L["출처"])
    option(middle, -88, L["제작템 포함"], "crafting", L["전문기술로 만드는 장비를 포함합니다."])
    option(middle, -110, L["퀘스트 보상"], "quests", L["퀘스트 보상을 포함합니다. (완료 여부와 상관없이 표시)"])
    option(middle, -132, L["던전"], "dungeonSources", nil, true)
    option(middle, -154, L["공격대"], "raidSources", nil, true)
    option(middle, -176, L["월드 드랍 (저확률)"], "auction", L["던전이 아닌 월드의 여러 잡몹이 아주 낮은 확률로 떨어뜨리는 아이템을 포함합니다."])
    option(middle, -198, L["출처 불명 (신규)"], "unknownItems",
        L["획득처를 알 수 없는 신규 아이템을 포함합니다. 아직 나오지 않은 아이템이 섞여 있을 수 있습니다."], true)
    stepper(middle, -223, L["기준 드랍률"], "minChance", 0, 20, 0.5, function(value) return format("<%.1f%%", value) end,
        L["드랍률이 이 값보다 낮은 출처는 '월드 드랍'으로 분류합니다. (0~20%)"])

    heading(middle, -252, L["구매 조건"])
    option(middle, -270, L["화폐 구매"], "currencyOffers", nil, true)
    option(middle, -292, L["평판 필요"], "reputationOffers", nil, true)
    stepper(middle, -328, L["슬롯당 표시 개수"], "perSlot", 2, 10, 1, function(value) return value .. L["개"] end,
        L["부위마다 역할별로 보여 줄 후보 수입니다. (2~10)"])

    heading(right, -70, L["정렬"])
    local resetSort = ns.CreateStyledButton(menu, 206, 22, L["추천순 (기본)"], false, function()
        ns.db.sortStats = {}
        menu:RefreshValues()
        ns:Refresh(true)
    end)
    resetSort:SetPoint("TOPLEFT", right, -88)
    local sortStats = ns.SORT_STATS or {}
    local sortColumns = 2
    for i, stat in ipairs(sortStats) do
        local col, row = (i - 1) % sortColumns, math.floor((i - 1) / sortColumns)
        local key = stat.key
        checkbox(right + col * 103, -114 - row * 22, 77, L[stat.label],
            function() return ns.db.sortStats and ns.db.sortStats[key] and true or false end,
            function(checked)
                ns.db.sortStats = ns.db.sortStats or {}
                ns.db.sortStats[key] = checked or nil
                ns:Refresh(true)
            end)
    end
    label(right, -120 - math.ceil(#sortStats / sortColumns) * 22,
        L["여러 개를 고르면 합계가 큰 순서"], "GameFontDisableSmall", 206)

    function menu:RefreshValues()
        for _, refresh in ipairs(refreshers) do refresh() end
    end
    menu:HookScript("OnShow", function(self)
        rangeDirty = false
        self:RefreshValues()
    end)
    menu:HookScript("OnHide", function()
        minEdit:ClearFocus()
        maxEdit:ClearFocus()
    end)
    if ns.UIKit.RegisterPopupMenu then ns.UIKit:RegisterPopupMenu(menu, button) end
    return menu
end

function MainGearAdvisorWindow.assembleFrame()
    local specs = ns:GetSpecList()
    nCols = #specs
    frameW = math.max(MIN_FRAME_W, SIDE_PAD + nCols * COL_MIN_W)
    colW = (frameW - SIDE_PAD) / nCols

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    containerFrame = CreateFrame("Frame", "BayzUIBestGearFrame", UIParent, template)
    containerFrame:SetSize(frameW, math.max(320, math.min(1000, (ns.db and ns.db.height) or FRAME_H)))
    containerFrame:SetFrameStrata("HIGH")
    containerFrame:SetClampedToScreen(true)
    containerFrame:SetMovable(true)
    containerFrame:EnableMouse(true)
    containerFrame:RegisterForDrag("LeftButton")
    ns.ApplyWindowTheme(containerFrame)

    local maxW = UIParent:GetWidth() * 0.96
    if maxW and maxW > 0 and frameW > maxW then containerFrame:SetScale(maxW / frameW) end

    containerFrame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    containerFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local anchorTarget, _, relativePoint, coordX, coordY = self:GetPoint()
        ns.db.point = { anchorTarget, relativePoint, coordX, coordY }
    end)
    containerFrame:SetScript("OnShow", function() ns:Refresh(true) end)
    containerFrame:Hide()
    tinsert(UISpecialFrames, "BayzUIBestGearFrame")

    local anchorPoint = ns.db.point
    if anchorPoint then containerFrame:SetPoint(anchorPoint[1], UIParent, anchorPoint[2], anchorPoint[3], anchorPoint[4]) else containerFrame:SetPoint("CENTER") end

    local controlHeight, controlGap, controlInset = 22, 6, 18
    local titleTop, viewTop = -8, -36
    local bodyTop = viewTop - controlHeight - 6
    local toolbar = containerFrame:CreateTexture(nil, "BACKGROUND", nil, -6)
    toolbar:SetPoint("TOPLEFT", 12, viewTop + 4)
    toolbar:SetPoint("BOTTOMRIGHT", containerFrame, "TOPRIGHT", -12, viewTop - controlHeight - 4)
    toolbar:SetColorTexture(0.086, 0.114, 0.145, 0.72)

    local close = ns.CreateStyledButton(containerFrame, controlHeight, controlHeight, "X", false, function() containerFrame:Hide() end)
    close:SetPoint("TOPRIGHT", -controlInset, titleTop)

    titleText = containerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    titleText:SetPoint("LEFT", containerFrame, "TOPLEFT", controlInset, titleTop - controlHeight / 2)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)

    local criteriaBtn = ns.CreateStyledButton(containerFrame, 96, controlHeight, L["BiS 기준"], false, function()
        if filterMenu then filterMenu:Hide() end
        if ns.ToggleBisCriteria then ns:ToggleBisCriteria() end
    end)
    attachHoverTooltip(criteriaBtn, L["BiS 기준"], L["점수와 BiS를 어떻게 정하는지 봅니다."])

    local tryOnBtn = ns.CreateStyledButton(containerFrame, 96, controlHeight, L["BiS 착용"], false, function()
        if filterMenu then filterMenu:Hide() end
        if ns.ToggleBisPreview then ns:ToggleBisPreview() end
    end)
    tryOnBtn:SetPoint("TOPRIGHT", -controlInset, viewTop)
    criteriaBtn:SetPoint("RIGHT", tryOnBtn, "LEFT", -controlGap, 0)
    attachHoverTooltip(tryOnBtn, L["BiS 착용"], L["캐릭터에 BiS를 입혀 보고 바뀌는 능력치를 봅니다."])
    containerFrame:HookScript("OnShow", function()
        if ns.ShowBisCriteriaOnOpen then ns:ShowBisCriteriaOnOpen() end
    end)
    containerFrame:HookScript("OnHide", function()
        if ns.HideBisCriteria then ns:HideBisCriteria() end
    end)

    local cfgBtn = ns.CreateStyledButton(containerFrame, 88, controlHeight, L["설정"], false, function() ns:ToggleSettingsWindow() end)
    cfgBtn:SetPoint("RIGHT", close, "LEFT", -controlGap, 0)
    attachHoverTooltip(cfgBtn, L["설정"], "/bzgear config")

    local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
    local classBtn = ns.CreateStyledButton(containerFrame, 120, controlHeight, (ns.viewClass and ns:ClassLabel(ns.viewClass) or L["내 캐릭터"]) .. " ▼", false)

    local itemBtn = ns.CreateStyledButton(containerFrame, 124, controlHeight, L["아이템 검색"], false, function() if ns.ToggleCatalogSearchWindow then ns:ToggleCatalogSearchWindow() end end)
    itemBtn:SetPoint("RIGHT", cfgBtn, "LEFT", -controlGap, 0)
    titleText:SetPoint("RIGHT", itemBtn, "LEFT", -12, 0)
    attachHoverTooltip(itemBtn, L["아이템 검색"], L["이름, 등급, 요구 레벨, 부위, 방어구/무기 종류, 획득처로 전체 아이템을 검색하는 창을 엽니다."])

    local classMenu = CreateFrame("Frame", nil, containerFrame, template)
    classMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    classMenu:SetFrameLevel(containerFrame:GetFrameLevel() + 30)
    classMenu:SetSize(120, (#CLASS_ORDER + 1) * 20 + 16)
    classMenu:EnableMouse(true)
    classMenu:SetPoint("TOPRIGHT", classBtn, "BOTTOMRIGHT", 0, -2)
    ns.ApplyWindowTheme(classMenu)
    MainGearAdvisorWindow.resolveSolidBG(classMenu)
    classMenu:Hide()
    local opts = { { nil, L["내 캐릭터"] } }
    for _, classToken in ipairs(CLASS_ORDER) do opts[#opts + 1] = { classToken, ns:ClassLabel(classToken) } end
    local classRows = {}
    for i, optionRef in ipairs(opts) do
        local buttonWidget = CreateFrame("Button", nil, classMenu)
        buttonWidget:SetSize(110, 20)
        buttonWidget:SetPoint("TOPLEFT", 5, -8 - (i - 1) * 20)

        buttonWidget.sel = buttonWidget:CreateTexture(nil, "BACKGROUND")
        buttonWidget.sel:SetAllPoints()
        buttonWidget.sel:SetColorTexture(0.945, 0.741, 0.341, 0.22)
        buttonWidget.sel:Hide()
        local resolvedValue = buttonWidget:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        resolvedValue:SetPoint("CENTER")
        buttonWidget.text, buttonWidget.value, buttonWidget.label = resolvedValue, optionRef[1], optionRef[2]
        buttonWidget:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        buttonWidget:SetScript("OnClick", function()
            classMenu:Hide()
            ns:SetViewClass(optionRef[1])
            ns:RebuildMainGearWindow(true)
        end)
        classRows[i] = buttonWidget
    end
    local function markSelectedClass()
        for _, row in ipairs(classRows) do
            local selected = row.value == ns.viewClass
            row.sel:SetShown(selected)
            row.text:SetText((selected and "> " or "") .. row.label)
            if selected then row.text:SetTextColor(0.945, 0.741, 0.341) else row.text:SetTextColor(0.929, 0.957, 0.969) end
            ns.UIKit:FitFontString(row.text, 102, 1)
        end
    end
    markSelectedClass()
    classMenu:HookScript("OnShow", markSelectedClass)
    attachHoverTooltip(classBtn, L["직업 보기"], L["다른 직업의 추천 장비를 봅니다. 이때는 내 장비와 비교하지 않는 보기 전용입니다. '내 캐릭터'를 고르면 돌아갑니다."])
    classBtn:SetScript("OnClick", function()
        classMenu:SetShown(not classMenu:IsShown())
    end)
    containerFrame:HookScript("OnHide", function() classMenu:Hide() end)
    if ns.UIKit.RegisterPopupMenu then ns.UIKit:RegisterPopupMenu(classMenu, classBtn) end

    MainGearAdvisorWindow.resolveSolidBG(containerFrame)
    local function ApplyAlpha(a)
        a = math.max(0.3, math.min(1, a or 0.92))
        if ns.Skin and ns.Skin.WindowAlpha(containerFrame, a) then return end
        if containerFrame.solidBG then containerFrame.solidBG:SetAlpha(a) end
        if containerFrame.SetBackdropColor then containerFrame:SetBackdropColor(0.071, 0.094, 0.122, a) end
        if containerFrame.SetBackdropBorderColor then containerFrame:SetBackdropBorderColor(0.204, 0.298, 0.357, math.min(1, a + 0.2)) end
    end
    ns.ApplyMainAlpha = ApplyAlpha
    ApplyAlpha(ns.db.mainAlpha or 0.92)

    local filterBtn = ns.CreateStyledButton(containerFrame, 100, controlHeight, L["필터 ▼"], false)
    filterBtn:SetPoint("TOPLEFT", controlInset, viewTop)
    classBtn:SetPoint("LEFT", filterBtn, "RIGHT", controlGap, 0)
    local gearFilters = MainGearAdvisorWindow.buildFilterMenu(containerFrame, filterBtn, template)
    filterMenu = gearFilters
    filterBtn:SetScript("OnClick", function()
        gearFilters:SetShown(not gearFilters:IsShown())
    end)
    gearFilters:HookScript("OnShow", function() classMenu:Hide() end)
    classMenu:HookScript("OnShow", function() gearFilters:Hide() end)
    containerFrame:HookScript("OnHide", function() gearFilters:Hide() end)
    attachHoverTooltip(filterBtn, L["필터"], L["요구 레벨, 정렬, 획득처 등 추천 조건을 설정합니다."])

    for i, spec in ipairs(specs) do
        local labelRegion = containerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        labelRegion:SetPoint("TOPLEFT", containerFrame, "TOPLEFT", 18 + (i - 1) * colW + 4, bodyTop)
        labelRegion:SetWidth(colW - 8)
        labelRegion:SetJustifyH("LEFT")
        labelRegion:SetWordWrap(false)
        labelRegion:SetTextColor(MainGearAdvisorWindow.resolveRoleColor(spec.nameKo or spec.name))
        labelRegion:SetText(spec.name)
        colHeaders[i] = labelRegion
        local accent = containerFrame:CreateTexture(nil, "ARTWORK")
        accent:SetColorTexture(MainGearAdvisorWindow.resolveRoleColor(spec.nameKo or spec.name))
        accent:SetPoint("TOPLEFT", containerFrame, "TOPLEFT", 22 + (i - 1) * colW, bodyTop - 17)
        accent:SetSize(colW - 10, 2)
    end
    local line = containerFrame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.204, 0.298, 0.357, 0.85)
    line:SetPoint("TOPLEFT", containerFrame, "TOPLEFT", 18, bodyTop - 18)
    line:SetSize(colW * nCols, 1)

    scrollFrame = CreateFrame("ScrollFrame", "BayzUIBestGearScroll", containerFrame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 18, bodyTop - 22)
    scrollFrame:SetPoint("BOTTOMRIGHT", -36, 38)
    child = CreateFrame("Frame", nil, scrollFrame)
    child:SetSize(colW * nCols, 10)
    scrollFrame:SetScrollChild(child)
    ns.ConfigureScrollWheelStep(scrollFrame, ROW_H)

    for i = 1, nCols - 1 do
        local dataEntry = child:CreateTexture(nil, "BACKGROUND")
        dataEntry:SetColorTexture(0.204, 0.298, 0.357, 0.5)
        dataEntry:SetWidth(1)
        dividers[i] = dataEntry
    end

    statusRegion = containerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusRegion:SetPoint("BOTTOMLEFT", 20, 18)
    statusRegion:SetPoint("BOTTOMRIGHT", -20, 18)
    statusRegion:SetJustifyH("LEFT")
    statusRegion:SetWordWrap(false)

    progress = CreateFrame("StatusBar", nil, containerFrame)
    progress:SetPoint("BOTTOMLEFT", 20, 9)
    progress:SetPoint("BOTTOMRIGHT", -40, 9)
    progress:SetHeight(6)
    progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    progress:SetStatusBarColor(0.945, 0.741, 0.341)
    progress:SetMinMaxValues(0, 1)
    local pbg = progress:CreateTexture(nil, "BACKGROUND")
    pbg:SetAllPoints()
    pbg:SetColorTexture(0, 0, 0, 0.6)
    progress:Hide()

    local statusBtn = CreateFrame("Button", nil, containerFrame)
    statusBtn:SetPoint("BOTTOMLEFT", 20, 14)
    statusBtn:SetPoint("BOTTOMRIGHT", -40, 14)
    statusBtn:SetHeight(18)
    statusBtn:SetScript("OnEnter", function(btn)
        local stateEntry = ns.stats
        GameTooltip:SetOwner(btn, "ANCHOR_TOP")
        GameTooltip:AddLine(L["아이템 현황"], 1, 1, 1)
        GameTooltip:AddLine(format(L["조건에 맞는 후보: %d개"], stateEntry.candidates), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(format(L["게임에서 확인된 아이템: %d개"], stateEntry.ready), 0.6, 0.9, 0.6)
        if stateEntry.pending + (stateEntry.skipped or 0) > 0 then
            GameTooltip:AddLine(format(L["확인되지 않은 아이템: %d개 (게임에 없는 아이템이면 계속 확인되지 않습니다)"], stateEntry.pending + (stateEntry.skipped or 0)), 1, 0.82, 0, true)
        end
        GameTooltip:AddLine(L["점수는 직업·역할별 스탯 가중치로 계산한 추정치입니다."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    statusBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    statusBtn:ClearAllPoints()
    statusBtn:SetPoint("BOTTOMLEFT", 20, 14)
    local function fitStatusBtn()
        local width = statusRegion:GetStringWidth() or 0
        local box = statusRegion:GetWidth() or 0
        if box > 0 and width > box then width = box end
        statusBtn:SetWidth(math.max(1, width))
        statusBtn:SetShown(width > 0)
    end
    hooksecurefunc(statusRegion, "SetText", fitStatusBtn)
    fitStatusBtn()

    pcall(function()
        containerFrame:SetResizable(true)
        if containerFrame.SetResizeBounds then containerFrame:SetResizeBounds(frameW, 320, frameW, 1000)
        elseif containerFrame.SetMinResize then containerFrame:SetMinResize(frameW, 320) containerFrame:SetMaxResize(frameW, 1000) end
    end)
    local cornerResizeGrip = CreateFrame("Button", nil, containerFrame)
    cornerResizeGrip:SetSize(16, 16)
    cornerResizeGrip:SetPoint("BOTTOMRIGHT", -8, 8)
    cornerResizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    cornerResizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    cornerResizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    cornerResizeGrip:SetScript("OnMouseDown", function() containerFrame:StartSizing("BOTTOM") end)
    cornerResizeGrip:SetScript("OnMouseUp", function()
        containerFrame:StopMovingOrSizing()
        ns.db.height = math.floor(containerFrame:GetHeight())
    end)
    cornerResizeGrip:SetScript("OnEnter", function(g)
        GameTooltip:SetOwner(g, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["드래그해서 창 높이를 조절합니다."], 1, 1, 1)
        GameTooltip:Show()
    end)
    cornerResizeGrip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ns.frame = containerFrame
end

function MainGearAdvisorWindow.dismissAll()
    for _, buttonWidget in ipairs(hbtns) do buttonWidget:Hide() end
    for _, rowEntry in ipairs(rowWidgets) do rowEntry:Hide() end
    for _, h in ipairs(headerPool) do h:Hide() end
    for _, dataEntry in ipairs(dividers) do dataEntry:Hide() end
end

function MainGearAdvisorWindow.presentMessage(text)
    MainGearAdvisorWindow.dismissAll()
    local h = headerPool[1] or MainGearAdvisorWindow.buildHeader(1)
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -8)
    h:SetWidth(math.min(colW * nCols - 8, 420))
    h:SetWordWrap(true)
    h:SetTextColor(1, 0.82, 0)
    h:SetText(text)
    h:Show()
    child:SetHeight(120)
end

function MainGearAdvisorWindow.assignProgress(frac)
    if not progress then return end
    if frac == nil then progress:Hide(); return end
    progress:SetValue(math.max(0, math.min(1, frac)))
    progress:Show()
end

function ns:UpdateProgress()
    if statusRegion and self.indexState == "running" then
        if self.indexStats.scanned then
            MainGearAdvisorWindow.assignProgress(self.indexStats.scanned / 400000)
        else
            MainGearAdvisorWindow.assignProgress(nil)
        end
        statusRegion:SetText("")
    end
end

function ns:UpdateUI()
    if ns.UpdateLauncher then ns:UpdateLauncher() end
    if not containerFrame then return end
    local class = ns:GetActiveClassToken()
    titleText:SetText(format("BayzUI - Best Gear  %s%s|r  Lv.%d", MainGearAdvisorWindow.formatColorAsHexCode(RAID_CLASS_COLORS[class]), (ns.ClassLabel and ns:ClassLabel(class)) or ns:GetActiveClassDisplayName() or "", UnitLevel("player")))
    local loVal, hiVal, hasAuto = self:GetLevelFilterRange()
    if filterMenu and filterMenu:IsShown() then filterMenu:RefreshValues() end

    local cfgFrame = ns.GetConfigFrame and ns.GetConfigFrame()
    if cfgFrame and cfgFrame:IsShown() and cfgFrame.RefreshCfg then
        cfgFrame.RefreshCfg()
    end

    MainGearAdvisorWindow.assignProgress(nil)
    local unitState = self.indexState
    if self.lastError and unitState == "done" then
        MainGearAdvisorWindow.presentMessage(L["계산 중 오류가 발생했습니다.\n\n"] .. tostring(self.lastError):sub(1, 400) .. L["\n\n(채팅창에도 출력됩니다. 이 내용을 알려주세요)"])
        statusRegion:SetText("")
        return
    end
    if unitState == "idle" or (unitState == "running" and not self.indexBaseReady) then
        MainGearAdvisorWindow.presentMessage(L["아이템 정보를 불러오는 중입니다..."])
        self:UpdateProgress()
        return
    elseif unitState == "empty" then
        MainGearAdvisorWindow.presentMessage(L["기본 장비 드랍 데이터를 읽지 못했습니다.\n\n/bzgear 진단 내용을 확인해 주세요."])
        statusRegion:SetText("")
        return
    end

    MainGearAdvisorWindow.dismissAll()
    local function isElementCurrentlyVisible(list)
        if not list or not self.db.upgradeOnly or (ns.searchText or "") ~= "" then return list end
        local outputList = {}

        for _, recordEntry in ipairs(list) do
            if recordEntry.upgrade or not recordEntry.comparable or recordEntry.bis == 2 or recordEntry.provisional or recordEntry.worn then outputList[#outputList + 1] = recordEntry end
        end
        return #outputList > 0 and outputList or nil
    end
    local plotBands = {}
    for _, band in ipairs(self.bands) do
        local itemCount = 0
        for siVal = 1, nCols do
            local leftPos = isElementCurrentlyVisible(self.views[siVal] and self.views[siVal][band.group.key])
            if leftPos and #leftPos > itemCount then itemCount = #leftPos end
        end
        if itemCount > 0 then plotBands[#plotBands + 1] = { group = band.group, count = itemCount } end
    end
    local coordY, hdrN, riVal = 0, 0, 0
    for _, band in ipairs(plotBands) do
        hdrN = hdrN + 1
        local collapsed = self.db.collapsed and self.db.collapsed[band.group.key]
        local hbVal = hbtns[hdrN] or MainGearAdvisorWindow.buildSlotHeader(hdrN)
        hbVal.key = band.group.key
        hbVal.label:SetText(band.group.label)
        hbVal.action:SetText(collapsed and L["펼치기"] or L["접기"])
        hbVal.indicator:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        hbVal:ClearAllPoints()
        hbVal:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -coordY)
        hbVal:SetSize(colW * nCols - 4, HEADER_H)
        hbVal:Show()
        coordY = coordY + HEADER_H
        if collapsed then coordY = coordY + 4 else
        for siVal = 1, nCols do
            local list = isElementCurrentlyVisible(self.views[siVal] and self.views[siVal][band.group.key])
            if list then
                for nodeEntry, recordEntry in ipairs(list) do
                    riVal = riVal + 1
                    local rowEntry = rowWidgets[riVal] or MainGearAdvisorWindow.buildRow(riVal)
                    rowEntry:SetSize(colW - 6, ROW_H)
                    rowEntry:ClearAllPoints()
                    rowEntry:SetPoint("TOPLEFT", child, "TOPLEFT", (siVal - 1) * colW + 2, -(coordY + (nodeEntry - 1) * ROW_H))
                    rowEntry.link, rowEntry.rec, rowEntry.baseIlvl, rowEntry.score, rowEntry.baseScore, rowEntry.bis = recordEntry.link, recordEntry.rec, recordEntry.baseIlvl, recordEntry.score, recordEntry.baseScore, recordEntry.bis
                    rowEntry.id = recordEntry.id
                    rowEntry.baseLink, rowEntry.weights = recordEntry.baseLink, recordEntry.weights
                    rowEntry.comparable, rowEntry.compareNote = recordEntry.comparable, recordEntry.compareNote
                    rowEntry.worn, rowEntry.rank, rowEntry.relic = recordEntry.worn, recordEntry.rank, recordEntry.relic
                    rowEntry.icon:SetTexture(recordEntry.rec.icon)
                    local quality = (ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[recordEntry.quality]) or { r = 0.5, g = 0.6, b = 0.7 }
                    rowEntry.accent:SetColorTexture(quality.r, quality.g, quality.b, 0.85)

                    if recordEntry.worn then
                        rowEntry.bg:SetColorTexture(0.075, 0.150, 0.210, 0.95)
                    else
                        rowEntry.bg:SetColorTexture(recordEntry.upgrade and 0.095 or 0.114, recordEntry.upgrade and 0.185 or 0.157, recordEntry.upgrade and 0.175 or 0.192, 0.95)
                    end
                    rowEntry.name:SetText(recordEntry.link)
                    local comparison
                    if recordEntry.worn then comparison = "|cff4bc8e8" .. L["착용 중"] .. "|r"
                    elseif recordEntry.relic then comparison = "|cff8ba9c4" .. L["역할 효과"] .. "|r"
                    elseif not recordEntry.comparable then comparison = "|cff8ba9c4" .. (recordEntry.compareNote or L["참고 장비"]) .. "|r"
                    elseif (recordEntry.baseScore or 0) <= 0 then comparison = "|cff68d9a4" .. L["빈 슬롯"] .. "|r"
                    else
                        local delta = (recordEntry.score - recordEntry.baseScore) / recordEntry.baseScore * 100

                        local deltaText = delta > 300 and L["+300% 이상"] or format("%+.1f%%", delta)
                        comparison = (recordEntry.upgrade and "|cff68d9a4▲ " or "|cff9baabd") .. deltaText .. "|r"
                    end

                    local badge = ""
                    if recordEntry.provisional then badge = " |cff9baabd" .. L["순위 확인 중"] .. "|r"
                    elseif recordEntry.bis == 2 then badge = " |cffffcf68BiS|r"
                    elseif recordEntry.rank then badge = " |cff9baabd" .. format(L["%d위"], recordEntry.rank) .. "|r" end
                    local scoreText = ""
                    if not recordEntry.relic then
                        scoreText = " · " .. (recordEntry.sortVal and format(L["정렬 %.1f"], recordEntry.sortVal) or format(L["점수 %.1f"], recordEntry.score))
                    end
                    rowEntry.sub:SetText(comparison .. scoreText .. badge)
                    local req = (recordEntry.req or 0) > 0 and format(L["요구 %d"], recordEntry.req) or L["요구 없음"]
                    rowEntry.source:SetText(req .. " · " .. self:FormatCompactDropSource(recordEntry.rec, recordEntry.id))
                    rowEntry:Show()
                end
            end
        end
        coordY = coordY + band.count * ROW_H + 6
        end
    end
    child:SetHeight(math.max(coordY, 10))

    if scrollFrame.UpdateScrollChildRect then scrollFrame:UpdateScrollChildRect() end
    C_Timer.After(0, function()
        if scrollFrame and scrollFrame.UpdateScrollChildRect then scrollFrame:UpdateScrollChildRect() end
        local range = scrollFrame and scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange()
        if range and scrollFrame:GetVerticalScroll() > range then scrollFrame:SetVerticalScroll(range) end
    end)
    for i, dataEntry in ipairs(dividers) do
        dataEntry:ClearAllPoints()
        dataEntry:SetPoint("TOPLEFT", child, "TOPLEFT", i * colW, 0)
        dataEntry:SetHeight(math.max(coordY, 10))
        dataEntry:Show()
    end

    if #plotBands == 0 then
        local rawMessage = self.stats.pending > 0 and L["아이템 정보를 불러오는 중입니다..."] or
            (self.db.upgradeOnly and L["현재 조건에서 업그레이드할 아이템이 없습니다.\n('업그레이드만' 체크를 풀거나 요구 레벨 범위를 넓혀보세요)"] or L["추천할 아이템이 없습니다."])
        MainGearAdvisorWindow.presentMessage(rawMessage)
    end

    local stateFlag = self.stats
    if (self.itemErrors or 0) > 0 then
        statusRegion:SetText(format(L["일부 아이템 처리 오류 %d건 (/bzgear 진단)"], self.itemErrors))
        return
    end
    local pend = ""
    if stateFlag.pending > 0 then
        MainGearAdvisorWindow.assignProgress(stateFlag.ready / math.max(1, stateFlag.ready + stateFlag.pending))
        pend = format(L[" · %d개 불러오는 중"], stateFlag.pending)
    elseif (stateFlag.skipped or 0) > 0 then
        pend = format(L[" · 게임에 없는 %d개 제외"], stateFlag.skipped)
    end
    statusRegion:SetText(format(L["요구 레벨 %d~%d%s · 확인된 아이템 %d개%s · 점수는 추정치"], loVal, hiVal, hasAuto and L["(자동)"] or "", stateFlag.ready, pend))
end

local configFrame, BlizzardOptionsCanvas

function ns:RebuildMainGearWindow(classOnly)
    if containerFrame then
        local wasShown = containerFrame:IsShown()
        containerFrame:Hide()
        containerFrame:ClearAllPoints()
        for i = #UISpecialFrames, 1, -1 do
            if UISpecialFrames[i] == "BayzUIBestGearFrame" then table.remove(UISpecialFrames, i) end
        end
        wipe(rowWidgets) wipe(headerPool) wipe(colHeaders) wipe(dividers) wipe(hbtns)
        filterMenu, containerFrame, ns.frame = nil, nil, nil
        MainGearAdvisorWindow.assembleFrame()
        if wasShown then containerFrame:Show() end
    end
    if classOnly then
        if ns.RefreshCatalogSearchForClass then ns:RefreshCatalogSearchForClass() end
        return
    end
    if ns.RebuildCatalogSearchWindow then ns:RebuildCatalogSearchWindow() end
    if configFrame then
        local wasCfgShown = configFrame:IsShown()
        configFrame:Hide()
        configFrame = nil
        if wasCfgShown then ns:ToggleSettingsWindow() end
    end
    if BlizzardOptionsCanvas and BlizzardOptionsCanvas.RefreshTexts then
        BlizzardOptionsCanvas:RefreshTexts()
    end
end

function ns:ToggleMainGearWindow()
    if not containerFrame then
        if not self.db then return end
        MainGearAdvisorWindow.assembleFrame()
    end
    if containerFrame:IsShown() then containerFrame:Hide() else containerFrame:Show() end
end

ns.ApplyAlpha = function(a) if ns.ApplyMainAlpha then ns.ApplyMainAlpha(a) end end
ns.GetConfigFrame = function() return configFrame end
ns.SetConfigFrame = function(f) configFrame = f end
ns.GetOptionsPanel = function() return BlizzardOptionsCanvas end
ns.SetOptionsPanel = function(anchorTarget) BlizzardOptionsCanvas = anchorTarget end

MainGearAdvisorWindow.CreateStyledButton = ns.CreateStyledButton
MainGearAdvisorWindow.CreateStyledEditBox = ns.CreateStyledEditBox
MainGearAdvisorWindow.RebuildMainGearWindow = ns.RebuildMainGearWindow
MainGearAdvisorWindow.ConfigureScrollWheelStep = ns.ConfigureScrollWheelStep
MainGearAdvisorWindow.ApplySolidBackdrop = ns.ApplySolidBackdrop
MainGearAdvisorWindow.ApplyWindowTheme = ns.ApplyWindowTheme
MainGearAdvisorWindow.ToggleMainGearWindow = ns.ToggleMainGearWindow
