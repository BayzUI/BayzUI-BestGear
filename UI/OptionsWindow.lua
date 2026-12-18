local ADDON, ns = ...

local PANEL_LANG_INDEX = { deDE = 1, frFR = 2, esES = 3, esMX = 3, ruRU = 4, zhCN = 5, zhTW = 6, de = 1, fr = 2, es = 3, ru = 4 }
local function panelText(code, ko, en, others)
    if code == "koKR" or code == "ko" then return ko end
    local index = PANEL_LANG_INDEX[code or ""]
    return (index and others and others[index]) or en
end
local type, pairs, ipairs, tonumber, tostring, select, pcall = type, pairs, ipairs, tonumber, tostring, select, pcall

local SettingsDialog = ns.SettingsDialog or {}
ns.SettingsDialog = SettingsDialog
local L = ns.L
local commitAlpha = ns.ApplyAlpha

local Theme = {
    bg     = { 0.071, 0.094, 0.122, 0.97 },
    bgSub  = { 0.114, 0.157, 0.192, 0.96 },
    border = { 0.204, 0.298, 0.357, 1.00 },
    accent = { 0.945, 0.741, 0.341, 1.00 },
    text   = { 0.929, 0.957, 0.969, 1.00 },
    muted  = { 0.655, 0.725, 0.773, 1.00 },
}
local GEAR_FINDER_ICON = "Interface\\AddOns\\BayzUI-BestGear\\Media\\icon"

local MANAGED_BY = {
    showEquipCompare = {
        addon = "BayzUI-Tooltip", title = "BayzUI - Tooltip",
        read = function()
            local tip = _G.BayzUI_Tooltip
            local item = type(tip) == "table" and type(tip.db) == "table" and tip.db.item
            if type(item) ~= "table" then return nil end
            return item.showEquipCompare ~= false
        end,
    },
}

function SettingsDialog.buildConfigWindow()
    if ns.GetConfigFrame() then return ns.GetConfigFrame() end
    local windowFrame = CreateFrame("Frame", "BayzUIBestGearConfig", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)

    if ns.GamePad and ns.GamePad.KeepOnScreen then ns.GamePad.KeepOnScreen(windowFrame) end
    windowFrame:SetSize(460, 332)
    local savedPoint = ns.db and ns.db.cfgPoint
    if type(savedPoint) == "table" and type(savedPoint[1]) == "string" then
        if not pcall(windowFrame.SetPoint, windowFrame, savedPoint[1], UIParent, savedPoint[2] or savedPoint[1], tonumber(savedPoint[3]) or 0, tonumber(savedPoint[4]) or 0) then
            windowFrame:ClearAllPoints()
            windowFrame:SetPoint("CENTER")
        end
    else
        windowFrame:SetPoint("CENTER")
    end
    windowFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    windowFrame:SetToplevel(true)
    windowFrame:SetClampedToScreen(true)
    windowFrame:SetMovable(true)
    windowFrame:EnableMouse(true)
    if windowFrame.SetBackdrop then
        ns.UIKit:ApplyBackdrop(windowFrame, 1, 1)
        windowFrame:SetBackdropColor(unpack(Theme.bg))
        windowFrame:SetBackdropBorderColor(unpack(Theme.border))
        if ns.Skin then ns.Skin.Window(windowFrame) end
    end
    if UISpecialFrames and not (tContains and tContains(UISpecialFrames, "BayzUIBestGearConfig")) then tinsert(UISpecialFrames, "BayzUIBestGearConfig") end

    local top = CreateFrame("Frame", nil, windowFrame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    top:SetPoint("TOPLEFT", windowFrame, "TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", windowFrame, "TOPRIGHT", -1, -1)
    top:SetHeight(56)
    if top.SetBackdrop then
        top:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        top:SetBackdropColor(unpack(Theme.bgSub))
    end
    top:EnableMouse(true)
    top:RegisterForDrag("LeftButton")
    top:SetScript("OnDragStart", function() windowFrame:StartMoving() end)
    top:SetScript("OnDragStop", function()
        windowFrame:StopMovingOrSizing()
        local point, _, relPoint, ox, oy = windowFrame:GetPoint()
        if ns.db and point then ns.db.cfgPoint = { point, relPoint, ox, oy } end
    end)

    local accentLine = top:CreateTexture(nil, "ARTWORK")
    accentLine:SetColorTexture(unpack(Theme.accent))
    accentLine:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 0, 0)
    accentLine:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT", 0, 0)
    accentLine:SetHeight(2)
    if ns.Skin then ns.Skin.Header(top, accentLine) end

    local titleIcon = top:CreateTexture(nil, "ARTWORK")
    titleIcon:SetSize(28, 28)
    titleIcon:SetPoint("TOPLEFT", 14, -14)
    titleIcon:SetTexture(GEAR_FINDER_ICON)

    local headingRegion = top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    headingRegion:SetPoint("TOPLEFT", 48, -11)
    headingRegion:SetText("BayzUI - Best Gear")
    headingRegion:SetTextColor(unpack(Theme.accent))

    local subtitleRegion = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitleRegion:SetPoint("TOPLEFT", headingRegion, "BOTTOMLEFT", 0, -3)
    subtitleRegion:SetWidth(365)
    subtitleRegion:SetJustifyH("LEFT")
    subtitleRegion:SetTextColor(unpack(Theme.muted))
    subtitleRegion:SetText(L["점수는 직업·역할별 스탯 가중치로 계산한 추정치입니다."])

    local cfgChecks = {}
    local syncCfg

    local function createSectionDivider(y, text)
        local resolvedValue = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        resolvedValue:SetPoint("TOPLEFT", 20, y)
        resolvedValue:SetTextColor(unpack(Theme.accent))
        resolvedValue:SetText(text)
        local line = windowFrame:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.204, 0.298, 0.357, 0.85)
        line:SetPoint("TOPLEFT", windowFrame, "TOPLEFT", 20, y - 18)
        line:SetPoint("TOPRIGHT", windowFrame, "TOPRIGHT", -20, y - 18)
        line:SetHeight(1)
        if ns.Skin then ns.Skin.Section(resolvedValue) end
        return resolvedValue
    end

    local function createStyledButton(x, y, w, h, text, isAccent, onClick)
        local buttonWidget = CreateFrame("Button", nil, windowFrame, BackdropTemplateMixin and "BackdropTemplate" or nil)
        buttonWidget:SetSize(w, h)
        buttonWidget:SetPoint("TOPLEFT", x, y)
        if buttonWidget.SetBackdrop then
            ns.UIKit:ApplyBackdrop(buttonWidget, 1, 1)
            if ns.Skin then ns.Skin.Button(buttonWidget, isAccent and "gold") end
        end
        local function applyNormalButtonLook()
            if not buttonWidget.SetBackdropColor then return end
            if isAccent then
                buttonWidget:SetBackdropColor(0.23, 0.19, 0.11, 0.96)
                buttonWidget:SetBackdropBorderColor(unpack(Theme.accent))
            else
                buttonWidget:SetBackdropColor(unpack(Theme.bgSub))
                buttonWidget:SetBackdropBorderColor(unpack(Theme.border))
            end
        end
        applyNormalButtonLook()
        local formatLocalizedLabel = buttonWidget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        formatLocalizedLabel:SetPoint("CENTER")
        formatLocalizedLabel:SetTextColor(unpack(isAccent and Theme.accent or Theme.text))
        formatLocalizedLabel:SetText(text or "")
        ns.UIKit:FitFontString(formatLocalizedLabel, w - 8, 1)
        buttonWidget.label = formatLocalizedLabel
        buttonWidget:SetScript("OnEnter", function()
            if buttonWidget.SetBackdropColor then
                buttonWidget:SetBackdropColor(0.20, 0.25, 0.30, 1)
                buttonWidget:SetBackdropBorderColor(unpack(Theme.accent))
            end
        end)
        buttonWidget:SetScript("OnLeave", applyNormalButtonLook)
        buttonWidget:SetScript("OnMouseDown", function() formatLocalizedLabel:SetPoint("CENTER", 1, -1) end)
        buttonWidget:SetScript("OnMouseUp", function() formatLocalizedLabel:SetPoint("CENTER", 0, 0) end)
        buttonWidget:SetScript("OnClick", onClick)
        return buttonWidget
    end

    local close = createStyledButton(428, -14, 22, 22, "X", false, function() windowFrame:Hide() end)
    close:SetFrameLevel(top:GetFrameLevel() + 3)

    local function createStyledCheckbox(x, y, w, text, key, tipText)
        local themeColor = CreateFrame("CheckButton", nil, windowFrame, "UICheckButtonTemplate")
        if ns.Skin then ns.Skin.Check(themeColor) end
        themeColor:SetSize(24, 24)
        themeColor:SetPoint("TOPLEFT", x, y)
        themeColor.key = key
        themeColor:SetScript("OnClick", function(self)
            ns.db[key] = self:GetChecked() and true or false
            if key == "iconShown" and ns.UpdateLauncher then ns:UpdateLauncher() end
            ns:Refresh(true)
            syncCfg()
        end)
        if tipText then
            if themeColor.SetMotionScriptsWhileDisabled then themeColor:SetMotionScriptsWhileDisabled(true) end
            themeColor:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(text, unpack(Theme.accent))
                ns:AddTooltipText(GameTooltip, tipText, 0.85, 0.90, 0.95)
                if self.ownerNote then ns:AddTooltipText(GameTooltip, self.ownerNote, 0.906, 0.486, 0.439) end
                GameTooltip:Show()
            end)
            themeColor:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        local displayText = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        displayText:SetPoint("LEFT", themeColor, "RIGHT", 4, 0)
        displayText:SetWidth(w or 180)
        displayText:SetJustifyH("LEFT")
        displayText:SetTextColor(unpack(Theme.text))
        displayText:SetText(text)
        ns.UIKit:FitFontString(displayText, w or 180, 2)
        themeColor.labelText, themeColor.baseText, themeColor.labelWidth = displayText, text, w or 180
        cfgChecks[#cfgChecks + 1] = themeColor
        return themeColor
    end

    createSectionDivider(-70, L["설정"])
    local langOpts = ns.LANGUAGE_OPTIONS or { { nil, "Auto" }, { "koKR", "한국어" }, { "enUS", "English" } }
    local langBtn = createStyledButton(250, -66, 190, 20, "", false, nil)
    local langItems = {}
    for index, optionRef in ipairs(langOpts) do langItems[index] = { value = optionRef[1], text = optionRef[2] } end

    ns.LanguageDropdown.Attach(langBtn, {
        items = langItems,
        colors = { bg = Theme.bg, border = Theme.border, accent = Theme.accent, text = Theme.text },
        get = function() return ns.db.lang end,
        set = function(code)
            ns.db.lang = code
            if ns.SetLang then ns.SetLang(ns.db.lang) end
            if ns.RelabelData then ns.RelabelData() end
            ns:RebuildMainGearWindow()
        end,
    })

    if ns.UIKit.RegisterPopupMenu and langBtn.languageList then ns.UIKit:RegisterPopupMenu(langBtn.languageList, langBtn) end

    createStyledCheckbox(18, -94, 180, L["아이템 툴팁에 획득처 표시"], "itemTooltip", L["가방·채팅 링크·상인 창 등 게임의 아이템 툴팁에 이 애드온이 아는 획득처와 BiS 여부를 붙입니다."])
    createStyledCheckbox(232, -94, 180, L["착용 장비 비교 툴팁 자동 표시"], "showEquipCompare", L["아이템에 마우스를 올리면 Shift 키를 누르지 않아도 현재 착용 중인 장비 비교 툴팁을 나란히 표시합니다."])
    createStyledCheckbox(18, -132, 180, L["화면에 아이콘 표시"], "iconShown", L["게임 화면에 떠 있는 실행 아이콘을 보여줍니다. 드래그해서 옮길 수 있습니다."])
    createStyledCheckbox(232, -132, 180, L["획득처 자동 기록"], "learn", L["던전·필드에서 줍거나 퀘스트 보상·상인에서 본 장비 중 데이터에 획득처가 없는 것을 자동으로 기록해, 툴팁과 목록에 '(직접 확인)'으로 보여줍니다."])

    local function attachTip(btn, title, tipText)
        btn:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(title, unpack(Theme.accent))
            ns:AddTooltipText(GameTooltip, tipText, 0.85, 0.90, 0.95)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    createStyledButton(20, -216, 204, 26, "BayzUI - Best Gear (/bzgear)", false, function()
        ns:ToggleMainGearWindow()
    end)
    createStyledButton(236, -216, 204, 26, L["아이템 검색"] .. " (/bzgear find)", false, function()
        if ns.ToggleCatalogSearchWindow then ns:ToggleCatalogSearchWindow() end
    end)

    local alphaLbl = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    alphaLbl:SetPoint("TOPLEFT", 20, -178)
    alphaLbl:SetTextColor(unpack(Theme.muted))
    alphaLbl:SetText(L["배경 불투명도"])
    ns.UIKit:FitFontString(alphaLbl, 96, 1)
    local alphaMinus = createStyledButton(120, -174, 24, 20, "-", false, function()
        ns.db.mainAlpha = math.max(0.3, math.floor(((ns.db.mainAlpha or 0.92) - 0.05) * 20 + 0.5) / 20)
        if ns.ApplyMainAlpha then ns.ApplyMainAlpha(ns.db.mainAlpha) end
        syncCfg()
    end)
    local alphaVal = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    alphaVal:SetPoint("LEFT", alphaMinus, "RIGHT", 2, 0)
    alphaVal:SetWidth(46)
    alphaVal:SetJustifyH("CENTER")
    alphaVal:SetTextColor(unpack(Theme.text))
    local alphaPlus = createStyledButton(194, -174, 24, 20, "+", false, function()
        ns.db.mainAlpha = math.min(1.0, math.floor(((ns.db.mainAlpha or 0.92) + 0.05) * 20 + 0.5) / 20)
        if ns.ApplyMainAlpha then ns.ApplyMainAlpha(ns.db.mainAlpha) end
        syncCfg()
    end)
    attachTip(alphaMinus, L["배경 불투명도"], L["추천 장비 창 배경의 불투명도입니다. 값이 클수록 배경이 진해집니다. (30~100%)"])
    attachTip(alphaPlus, L["배경 불투명도"], L["추천 장비 창 배경의 불투명도입니다. 값이 클수록 배경이 진해집니다. (30~100%)"])

    createStyledButton(20, -258, 204, 28, L["창 위치 초기화"] .. " / " .. L["아이콘 복원"], false, function()
        ns.db.point = nil
        ns.db.iconShown = true
        if ns.frame then ns.frame:ClearAllPoints(); ns.frame:SetPoint("CENTER") end
        if ns.ResetLauncher then ns:ResetLauncher() end
        if ns.ResetExtraWindowPositions then ns:ResetExtraWindowPositions() end
        if syncCfg then syncCfg() end
        if ns.Print then ns.Print(L["창 위치를 초기화했습니다."]) end
    end)
    createStyledButton(236, -258, 204, 28, L["후원"], true, function()
        ns:ShowDonate()
    end)

    local footerRegion = windowFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footerRegion:SetPoint("BOTTOMRIGHT", -20, 10)
    footerRegion:SetText("BayzUI - Best Gear · /bzgear")
    footerRegion:SetTextColor(unpack(Theme.muted))

    syncCfg = function()
        if not ns.db then return end
        for _, themeColor in ipairs(cfgChecks) do
            local checked = ns.db[themeColor.key] and true or false
            local owner = MANAGED_BY[themeColor.key]

            if owner and ns:IsAddOnLoadedSafe(owner.addon) and (owner.addon ~= ns.EQUIP_COMPARE_OWNER or ns:EquipCompareOwned()) then

                local ok, ownerValue = pcall(owner.read)
                if ok and ownerValue ~= nil then checked = ownerValue and true or false end
                themeColor.ownerNote = string.format(L["%s에서 설정합니다"], owner.title)
                themeColor:Disable()
                themeColor.labelText:SetText(themeColor.baseText .. " |cff8398a6(" .. themeColor.ownerNote .. ")|r")
                themeColor.labelText:SetTextColor(unpack(Theme.muted))
                ns.UIKit:FitFontString(themeColor.labelText, themeColor.labelWidth, 2)
            elseif owner then
                themeColor.ownerNote = nil
                themeColor:Enable()
                themeColor.labelText:SetText(themeColor.baseText)
                themeColor.labelText:SetTextColor(unpack(Theme.text))
                ns.UIKit:FitFontString(themeColor.labelText, themeColor.labelWidth, 2)
            end
            themeColor:SetChecked(checked)
        end
        alphaVal:SetText(string.format("%d%%", (ns.db.mainAlpha or 0.92) * 100 + 0.5))
        local langLabel = "Auto"
        for _, optionRef in ipairs(langOpts) do
            if optionRef[1] == ns.db.lang then langLabel = optionRef[2]; break end
        end
        langBtn.label:SetText(L["언어"] .. ": " .. langLabel .. " ▼")
        ns.UIKit:FitFontString(langBtn.label, 182, 1)
    end

    windowFrame.RefreshCfg = syncCfg
    windowFrame:SetScript("OnShow", syncCfg)
    syncCfg()
    windowFrame:Hide()
    ns.SetConfigFrame(windowFrame)
    return windowFrame
end

function ns:ToggleSettingsWindow()
    if not self.db then return end
    local windowFrame = SettingsDialog.buildConfigWindow()
    windowFrame:SetShown(not windowFrame:IsShown())
    if windowFrame:IsShown() then windowFrame:Raise() end
end

function ns:RegisterOptionsPanel()
    if ns.GetOptionsPanel() then return end
    local panelFrameEntry = CreateFrame("Frame", "BayzUIBestGearOptionsPanel", UIParent)
    panelFrameEntry.name = "BayzUI - Best Gear"
    ns.SetOptionsPanel(panelFrameEntry)

    local iconTex = panelFrameEntry:CreateTexture(nil, "ARTWORK")
    iconTex:SetSize(32, 32)
    iconTex:SetPoint("TOPLEFT", 18, -18)
    iconTex:SetTexture(GEAR_FINDER_ICON)

    local headingRegion = panelFrameEntry:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    headingRegion:SetPoint("LEFT", iconTex, "RIGHT", 10, 0)
    headingRegion:SetText("BayzUI - Best Gear")
    headingRegion:SetTextColor(unpack(Theme.accent))

    local desc = panelFrameEntry:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", iconTex, "BOTTOMLEFT", 0, -14)
    desc:SetWidth(520)
    desc:SetJustifyH("LEFT")

    local launchBtn = ns.CreateStyledButton(panelFrameEntry, 240, 28, "", true, function()
        ns:ToggleSettingsWindow()
    end)
    launchBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)

    local hint = panelFrameEntry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", launchBtn, "BOTTOMLEFT", 0, -14)
    hint:SetTextColor(unpack(Theme.muted))

    function panelFrameEntry:RefreshTexts()
        local code = ns.GetActiveLocale and ns.GetActiveLocale() or "koKR"
        desc:SetText(panelText(code, "내 직업과 레벨에서 착용할 수 있는 추천 장비와 획득처(던전·제작·퀘스트)를 딜·탱·힐 역할별로 비교합니다.", "Finds the best gear for your class and level with drop, craft, and quest sources across DPS, Tank, and Healer roles.", { "Findet die beste Ausrüstung für deine Klasse und Stufe samt Quelle (Beute, Herstellung, Quest) und vergleicht Schaden, Tank und Heiler.", "Trouve le meilleur équipement pour votre classe et votre niveau, avec sa source (butin, artisanat, quête), en comparant DPS, tank et soigneur.", "Encuentra el mejor equipo para tu clase y nivel, con su origen (botín, fabricación, misión), comparando DPS, tanque y sanador.", "Подбирает лучшую экипировку для вашего класса и уровня с источником (добыча, ремесло, задание) и сравнивает роли бойца, танка и лекаря.", "为你的职业和等级找出最佳装备及其来源（掉落、制造、任务），并比较输出、坦克和治疗。", "為你的職業和等級找出最佳裝備及其來源（掉落、製造、任務），並比較輸出、坦克和治療。" }))
        launchBtn:SetText(panelText(code, "설정", "Settings", { "Einstellungen", "Options", "Opciones", "Настройки", "设置", "設定" }) .. " (/bzgear)")
        hint:SetText(panelText(code, "채팅창에 /bzgear 또는 /bzgear config를 입력해도 열립니다.", "Type /bzgear or /bzgear config in chat to open settings.", { "Du kannst die Einstellungen auch mit /bzgear oder /bzgear config im Chat öffnen.", "Vous pouvez aussi ouvrir les options en tapant /bzgear ou /bzgear config dans le chat.", "También puedes abrir las opciones escribiendo /bzgear o /bzgear config en el chat.", "Настройки также открываются командой /bzgear или /bzgear config в чате.", "也可以在聊天框输入 /bzgear 或 /bzgear config 打开设置。", "也可以在聊天框輸入 /bzgear 或 /bzgear config 開啟設定。" }))
    end
    panelFrameEntry:SetScript("OnShow", function(self) self:RefreshTexts() end)
    panelFrameEntry:RefreshTexts()

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local isCallOk, categoryKey = pcall(Settings.RegisterCanvasLayoutCategory, panelFrameEntry, panelFrameEntry.name)
        if isCallOk and categoryKey then pcall(Settings.RegisterAddOnCategory, categoryKey) end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panelFrameEntry)
    end
end

SettingsDialog.ToggleSettingsWindow = ns.ToggleSettingsWindow
