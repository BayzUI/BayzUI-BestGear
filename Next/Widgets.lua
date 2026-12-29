local ADDON, ns = ...

local type, pairs, ipairs, select, unpack, tonumber, pcall = type, pairs, ipairs, select, unpack, tonumber, pcall
local setmetatable = setmetatable
local floor, max, min = math.floor, math.max, math.min

local Core = ns.Core
local W = {}
ns.Widgets = W

local ACCENT = { 1, 0.827, 0.373 }
local ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\icon"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local HEADER, PAD = 30, 10
local TONES = {
    steel = { 0.20, 0.29, 0.35 }, gold = { 0.62, 0.45, 0.14 }, red = { 0.58, 0.26, 0.22 },
    green = { 0.36, 0.50, 0.18 }, blue = { 0.16, 0.46, 0.56 },
}
local POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

W.ACCENT, W.ICON, W.HEADER, W.PAD = ACCENT, ICON, HEADER, PAD

local Look = nil
local function looks()
    return false
end
local PLATES = { steel = "blue", blue = "blue", gold = "orange", red = "red", green = "green" }
local RIM = 2
local SOFT = { 0.78, 0.82, 0.90 }
local WARM = 0.22
local BOX = 18

local function skin(part, ...)
    local s = ns.Skin
    if type(s) ~= "table" or (tonumber(s.version) or 0) < 3 then return false end
    local fn = s[part]
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function paint(host, layer, r, g, b, a, sub)
    local tex = host:CreateTexture(nil, layer, nil, sub)
    tex:SetColorTexture(r, g, b, a or 1)
    return tex
end

local function edges(host, layer, r, g, b, a, size)
    size = size or 1
    local top = paint(host, layer, r, g, b, a)
    top:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    top:SetHeight(size)
    local bottom = paint(host, layer, r, g, b, a)
    bottom:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(size)
    local left = paint(host, layer, r, g, b, a)
    left:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    left:SetWidth(size)
    local right = paint(host, layer, r, g, b, a)
    right:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(size)
    return { top, bottom, left, right }
end

local function inked(host, layer, name, alpha, sub)
    local r, g, b = Look.Color(name)
    return paint(host, layer, r, g, b, alpha, sub)
end

local function inset(tex, outer)
    tex:SetPoint("TOPLEFT", outer, "TOPLEFT", RIM, -RIM)
    tex:SetPoint("BOTTOMRIGHT", outer, "BOTTOMRIGHT", -RIM, RIM)
    return tex
end

local function showAll(list, on)
    for i = 1, #list do
        if on then list[i]:Show() else list[i]:Hide() end
    end
end

local labels = {}
local afterText = {}

local function write(region, entry)
    local text
    if type(entry) == "function" then
        text = entry()
    elseif entry.n > 0 then
        text = ns.F(entry.ko, entry.en, unpack(entry, 1, entry.n))
    else
        text = ns.T(entry.ko, entry.en)
    end
    region:SetText(text or "")
    local after = afterText[region]
    if after then after(region) end
end

function W.SetText(region, ko, en, ...)
    if type(ko) == "function" then
        labels[region] = ko
        write(region, ko)
    elseif ko ~= nil and en ~= nil then
        local n = select("#", ...)
        local entry = { ko = ko, en = en, n = n, ... }
        labels[region] = entry
        write(region, entry)
    else
        labels[region] = nil
        region:SetText(ko or "")
        local after = afterText[region]
        if after then after(region) end
    end
    return region
end

local function label(region, text)
    if type(text) == "table" then return W.SetText(region, text[1], text[2], unpack(text, 3)) end
    return W.SetText(region, text)
end

local function textOf(text)
    if type(text) == "function" then return text() end
    if type(text) == "table" then
        if text[3] ~= nil then return ns.F(text[1], text[2], unpack(text, 3)) end
        return ns.T(text[1], text[2])
    end
    return text
end
W.TextOf = textOf

function W.Label(parent, text, font)
    local region = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    region:SetJustifyH("LEFT")
    label(region, text)
    return region
end

function W.Section(parent, text)
    local region = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    region:SetJustifyH("LEFT")
    label(region, text)
    if looks() then
        Look.Text(region)
        region:SetTextColor(Look.Color("yellow"))
    elseif not skin("Section", region) then
        region:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    end
    return region
end

function W.HideTip(owner)
    local tip = GameTooltip
    if owner == nil or tip:IsOwned(owner) then tip:Hide() end
end

function W.OwnTip(tip, owner, anchor)
    tip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    local addon = rawget(_G, "BayzUI_Tooltip")
    local follow = type(addon) == "table" and addon.FollowCursor
    if type(follow) == "function" then pcall(follow, tip, owner) end
end

function W.Tip(owner, title, text, anchor)
    local tip = GameTooltip
    local hasTitle, hasText = type(title) == "string" and title ~= "", type(text) == "string" and text ~= ""
    if not hasTitle and not hasText then return false end
    W.OwnTip(tip, owner, anchor)
    if hasTitle then tip:AddLine(title, 1, 0.82, 0) end
    if hasText then tip:AddLine(text, 1, 1, 1, true) end
    tip:Show()
    return true
end

function W.ItemTip(owner, item, anchor)
    local tip = GameTooltip
    local kind = type(item)
    if kind ~= "number" and kind ~= "string" then return false end
    W.OwnTip(tip, owner, anchor)
    local ok
    if kind == "number" then
        ok = pcall(tip.SetItemByID, tip, item)
    else
        ok = pcall(tip.SetHyperlink, tip, item)
    end
    if not ok then
        tip:Hide()
        return false
    end
    tip:Show()
    return true
end

local function attachTip(part, title, tip)
    if not tip then return end
    if part.SetMotionScriptsWhileDisabled then pcall(part.SetMotionScriptsWhileDisabled, part, true) end
    part:HookScript("OnEnter", function(self) W.Tip(self, textOf(title), textOf(tip)) end)
    part:HookScript("OnLeave", W.HideTip)
end

function W.Enable(part, on)
    on = on and true or false
    if type(part) ~= "table" then return end
    if part.parts then
        part.disabled = not on
        for i = 1, #part.parts do W.Enable(part.parts[i], on) end
        return
    end
    if part.Enable and part.Disable then
        if on then part:Enable() else part:Disable() end
    end
    part:SetAlpha(on and 1 or 0.4)
end

local function pressed(self) if self.face and self:IsEnabled() then self.face:SetAlpha(0.6) end end
local function released(self) if self.face then self.face:SetAlpha(1) end end

local function plainButton(button, tone)
    local c = TONES[tone] or TONES.steel
    local rim = paint(button, "BACKGROUND", 0.02, 0.03, 0.04, 1)
    rim:SetAllPoints(button)
    local face = paint(button, "BORDER", c[1], c[2], c[3], 1)
    face:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    face:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    local glow = paint(button, "HIGHLIGHT", 1, 1, 1, 0.10)
    glow:SetAllPoints(face)
    button.face = face
    button:HookScript("OnMouseDown", pressed)
    button:HookScript("OnMouseUp", released)
    button:HookScript("OnHide", released)
end

local function plateDim(self, alpha)
    local plate = self.plate
    plate.face:SetAlpha(alpha)
    plate.band:SetAlpha(alpha)
    plate.lip:SetAlpha(alpha)
end
local function platePressed(self) if self:IsEnabled() then plateDim(self, 0.6) end end
local function plateReleased(self) plateDim(self, 1) end

local function lookButton(button, tone)
    local plate = Look.Plate(button, PLATES[tone] or "blue")
    button.plate = plate
    Look.Text(button.text)
    button.text:SetTextColor(1, 1, 1)
    local glow = paint(button, "HIGHLIGHT", 1, 1, 1, 0.14)
    glow:SetAllPoints(plate.face)
    button:HookScript("OnMouseDown", platePressed)
    button:HookScript("OnMouseUp", plateReleased)
    button:HookScript("OnHide", plateReleased)
end

local function drawButton(button, tone)
    if looks() then
        lookButton(button, tone)
    elseif not skin("Button", button, tone) then
        plainButton(button, tone)
    end
end

local function buttonLabel(self, ko, en, ...)
    if type(ko) == "table" then return label(self.text, ko) end
    return W.SetText(self.text, ko, en, ...)
end

function W.Button(parent, spec)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(spec.width or 80, spec.height or 22)
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.text = text
    drawButton(button, spec.tone)
    if spec.right then button:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    button:SetScript("OnClick", function(self, mouseButton)
        if spec.onClick then spec.onClick(self, mouseButton) end
    end)
    button.SetLabel = buttonLabel
    label(text, spec.text)
    attachTip(button, spec.text, spec.tip)
    return button
end

function W.Panel(parent)
    local frame = CreateFrame("Frame", nil, parent)
    if looks() then
        frame.panel = Look.Panel(frame, "card")
    elseif not skin("Card", frame) then
        local bg = paint(frame, "BACKGROUND", 0.05, 0.065, 0.08, 0.96)
        bg:SetAllPoints(frame)
        edges(frame, "BORDER", 0.20, 0.29, 0.35, 1)
    end
    return frame
end

local Tabs = {}
Tabs.__index = Tabs

local function lookTab(button)
    local panel = Look.Panel(button, "band")
    local night, orange = Look.COLORS.night, Look.COLORS.orange
    local warm = paint(button, "BORDER", night[1] + (orange[1] - night[1]) * WARM, night[2] + (orange[2] - night[2]) * WARM,
        night[3] + (orange[3] - night[3]) * WARM, 1)
    warm:SetAllPoints(panel.ground)
    warm:Hide()
    local glow = paint(button, "HIGHLIGHT", 1, 1, 1, 0.10)
    glow:SetAllPoints(panel.ground)
    Look.Text(button.text)
    button.panel, button.warm = panel, warm
end

local function markTab(button, on)
    local panel = button.panel
    if panel then
        panel:SetEdge(on and "orange" or nil)
        if on then
            button.warm:Show()
            button.text:SetTextColor(1, 1, 1)
        else
            button.warm:Hide()
            button.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        end
        return
    end
    if skin("Select", button, on) then return end
    if not button.face then
        local rim = paint(button, "BACKGROUND", 0.02, 0.03, 0.04, 1)
        rim:SetAllPoints(button)
        local face = paint(button, "BORDER", 0.09, 0.11, 0.13, 1)
        face:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
        face:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
        local glow = paint(button, "HIGHLIGHT", 1, 1, 1, 0.08)
        glow:SetAllPoints(face)
        local line = paint(button, "ARTWORK", ACCENT[1], ACCENT[2], ACCENT[3], 1)
        line:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1, 1)
        line:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
        line:SetHeight(2)
        button.face, button.line = face, line
    end
    if on then
        button.face:SetColorTexture(0.20, 0.17, 0.10, 1)
        button.line:Show()
        button.text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    else
        button.face:SetColorTexture(0.09, 0.11, 0.13, 1)
        button.line:Hide()
        button.text:SetTextColor(0.78, 0.80, 0.82)
    end
end

local function markTabs(tabs)
    for key, button in pairs(tabs.buttons) do
        local on = key == tabs.selected
        button.selected = on
        markTab(button, on)
        local page = tabs.pages[key]
        if page then
            if on then page:Show() else page:Hide() end
        end
    end
end

function Tabs:Selected() return self.selected end

function Tabs:Select(key, quiet)
    if self.buttons[key] == nil or key == self.selected then return false end
    self.selected = key
    markTabs(self)
    if not quiet and self.spec.onSelect then self.spec.onSelect(key) end
    return true
end

function Tabs:Page(key, frame)
    self.pages[key] = frame
    if key == self.selected then frame:Show() else frame:Hide() end
    return frame
end

function W.Tabs(parent, spec)
    local tabs = setmetatable({ spec = spec, buttons = {}, pages = {}, selected = spec.selected }, Tabs)
    local height = spec.height or 24
    local frame = CreateFrame("Frame", nil, parent)
    tabs.frame = frame
    local x = 0
    for _, item in ipairs(spec.items) do
        local button = CreateFrame("Button", nil, frame)
        local width = item.width or spec.tabWidth or 96
        button:SetSize(width, height)
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, 0)
        local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.text, button.key = text, item.key
        label(text, item.text)
        if looks() then lookTab(button) end
        button:SetScript("OnClick", function(self) tabs:Select(self.key) end)
        tabs.buttons[item.key] = button
        if tabs.selected == nil then tabs.selected = item.key end
        x = x + width + 4
    end
    frame:SetSize(max(1, x - 4), height)
    markTabs(tabs)
    return tabs
end

local function checkSync(self)
    local get = self.spec.get
    local on = get and get() and true or false
    self:SetChecked(on)
    local mark = self.mark
    if mark then
        mark:SetShown(on)
        self.tick:SetShown(on)
    end
    return on
end

local function checkHit(text)
    local check = text:GetParent()

    check:SetHitRectInsets(0, -(floor(text:GetStringWidth() or 0) + 4), 0, 0)
end

local function boxLit(self) self.lit:Show() end
local function boxDark(self) self.lit:Hide() end

local function lookCheck(check)
    local box = CreateFrame("Frame", nil, check)
    box:SetSize(BOX, BOX)
    box:SetPoint("CENTER", check, "CENTER", 0, 0)
    local ground = Look.Panel(box, "input")
    local mark = Look.Plate(box, "green")
    local lit = paint(box, "ARTWORK", 1, 1, 1, 0.14)
    lit:SetAllPoints(ground.ground)
    lit:Hide()
    local tick = box:CreateTexture(nil, "OVERLAY")
    tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    tick:SetVertexColor(Look.Color("ink"))
    tick:SetSize(BOX + 4, BOX + 4)
    tick:SetPoint("CENTER", box, "CENTER", 0, 0)
    check.box, check.mark, check.tick, check.lit = box, mark, tick, lit
    check:HookScript("OnEnter", boxLit)
    check:HookScript("OnLeave", boxDark)
    check:HookScript("OnHide", boxDark)
end

function W.Check(parent, spec)
    local check = CreateFrame("CheckButton", nil, parent)
    check:SetSize(22, 22)
    check.spec = spec
    local look = looks()
    if not look then
        check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
        check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
        check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
        check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    local text = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetJustifyH("LEFT")
    if spec.width then
        text:SetWidth(max(10, spec.width - 24))
        text:SetWordWrap(false)
    end
    check.text = text

    check:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        if self.spec.set then self.spec.set(on, self) end
        checkSync(self)
    end)
    if look then lookCheck(check) else skin("Check", check) end
    check.Sync = checkSync
    afterText[text] = checkHit
    label(text, spec.text)
    attachTip(check, spec.text, spec.tip)
    checkSync(check)
    return check
end

local function focusMark(box, on)
    if box.panel then
        box.panel:SetEdge(on and "orange" or nil)
    else
        showAll(box.ring, on)
    end
end

function W.Input(parent, spec)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(spec.width or 120, spec.height or 20)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(5, 5, 0, 0)
    if spec.maxLetters then box:SetMaxLetters(spec.maxLetters) end
    if spec.numeric then box:SetNumeric(true) end
    if looks() then
        box.panel = Look.Panel(box, "input")
    else
        if not skin("Input", box) then
            local rim = paint(box, "BACKGROUND", 0.17, 0.24, 0.29, 1)
            rim:SetAllPoints(box)
            local face = paint(box, "BORDER", 0.03, 0.045, 0.06, 1)
            face:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
            face:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
        end

        local ring = edges(box, "OVERLAY", ACCENT[1], ACCENT[2], ACCENT[3], 1)
        showAll(ring, false)
        box.ring = ring
    end
    local hint
    if spec.placeholder then
        hint = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        hint:SetPoint("LEFT", box, "LEFT", 6, 0)
        label(hint, spec.placeholder)
        box.hint = hint
    end
    box:SetScript("OnEditFocusGained", function(self)
        focusMark(self, true)
        self:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        focusMark(self, false)
        self:HighlightText(0, 0)
        if spec.onLeave then spec.onLeave(self) end
    end)
    box:SetScript("OnTextChanged", function(self, byUser)
        local text = self:GetText() or ""
        if hint then
            if text == "" then hint:Show() else hint:Hide() end
        end
        if spec.onChange then spec.onChange(text, byUser and true or false, self) end
    end)
    box:SetScript("OnEnterPressed", function(self)
        if spec.onEnter then spec.onEnter(self:GetText() or "", self) end
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        if spec.onEscape then spec.onEscape(self) end
        self:ClearFocus()
    end)
    box:SetScript("OnHide", function(self) focusMark(self, false) end)
    return box
end

local Ctl = {}
Ctl.__index = Ctl

local function snap(spec, value)
    local lo, hi, step = spec.min or 0, spec.max or 100, spec.step or 1
    value = tonumber(value)
    if not value or value ~= value then return nil end
    if value < lo then value = lo elseif value > hi then value = hi end
    value = lo + floor((value - lo) / step + 0.5) * step
    if value > hi then value = hi end
    return floor(value * 10000 + 0.5) / 10000
end

local function plain(value)
    if value == floor(value) then return ("%d"):format(value) end
    return (("%.4f"):format(value):gsub("0+$", ""))
end

function Ctl:Value()
    local spec = self.spec
    return snap(spec, spec.get and spec.get()) or spec.min or 0
end

function Ctl:Show(value)
    local spec = self.spec
    self.shown = value
    if self.box then
        if not self.box:HasFocus() then self.box:SetText(plain(value)) end
    elseif self.text then
        self.text:SetText(spec.format and spec.format(value) or plain(value))
    end
    if self.bar then
        local lo, hi = spec.min or 0, spec.max or 100
        local part = hi > lo and (value - lo) / (hi - lo) or 0
        local width = self.barWidth
        self.thumb:SetPoint("CENTER", self.bar, "LEFT", part * width, 0)
        self.fill:SetWidth(max(1, part * width - (self.fillStart or 0)))
    end
end

function Ctl:Sync()
    self:Show(self:Value())
end

function Ctl:Set(value)
    local spec = self.spec
    value = snap(spec, value)
    if value == nil then
        self:Sync()
        return false
    end
    local changed = value ~= self:Value()
    if changed and spec.set then spec.set(value) end
    self:Sync()
    return changed
end

function Ctl:Step(direction, big)
    local spec = self.spec
    local step = big and spec.bigStep or spec.step or 1
    return self:Set(self:Value() + direction * step)
end

local function stepButton(ctl, frame, sign, direction)
    return W.Button(frame, { text = sign, width = 20, height = 20, right = true,
        onClick = function(_, mouseButton)
            ctl:Step(direction, mouseButton == "RightButton" or (IsShiftKeyDown() and true or false))
        end })
end

function W.Number(parent, spec)
    local ctl = setmetatable({ spec = spec, parts = {} }, Ctl)
    local width = spec.width or 110
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, 22)
    ctl.frame = frame
    local minus = stepButton(ctl, frame, "-", -1)
    minus:SetPoint("LEFT", frame, "LEFT", 0, 0)
    local plus = stepButton(ctl, frame, "+", 1)
    plus:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    ctl.minus, ctl.plus = minus, plus
    ctl.parts[1], ctl.parts[2] = minus, plus
    if spec.input == false then
        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", minus, "RIGHT", 2, 0)
        text:SetPoint("RIGHT", plus, "LEFT", -2, 0)
        text:SetJustifyH("CENTER")
        if looks() then Look.Text(text, "number") end
        ctl.text = text
    else
        local box
        box = W.Input(frame, { width = width - 48, height = 20, maxLetters = spec.maxLetters or 8,
            onEnter = function(text) ctl:Set(text) end,
            onEscape = function() ctl.skip = true end,
            onLeave = function()
                local skip = ctl.skip
                ctl.skip = nil
                if skip then ctl:Sync() else ctl:Set(box:GetText()) end
            end })
        box:SetPoint("LEFT", minus, "RIGHT", 4, 0)
        box:SetJustifyH("CENTER")
        if box.panel then box:SetTextColor(Look.Color("yellow")) end
        ctl.box = box
        ctl.parts[3] = box
    end
    attachTip(minus, spec.text, spec.tip)
    attachTip(plus, spec.text, spec.tip)
    ctl:Sync()
    return ctl
end

local function dragStop(ctl, keep)
    local bar = ctl.bar
    bar:SetScript("OnUpdate", nil)
    if not ctl.dragging then return end
    ctl.dragging = nil
    if keep and ctl.spec.live == false then ctl:Set(ctl.shown) else ctl:Sync() end
end

local function dragStep(ctl)
    local spec, bar = ctl.spec, ctl.bar
    local x = GetCursorPosition()
    local scale, left = bar:GetEffectiveScale(), bar:GetLeft()
    if not (x and left and scale and scale > 0) then return end
    local part = (x / scale - left) / ctl.barWidth
    if part < 0 then part = 0 elseif part > 1 then part = 1 end
    local lo, hi = spec.min or 0, spec.max or 100
    local value = snap(spec, lo + part * (hi - lo))
    if value == nil or value == ctl.shown then return end
    if spec.live == false then ctl:Show(value) else ctl:Set(value) end
end

function W.Slider(parent, spec)
    local ctl = setmetatable({ spec = spec, parts = {} }, Ctl)
    local width, valueWidth = spec.width or 200, spec.valueWidth or 44
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, 22)
    ctl.frame = frame
    local minus = stepButton(ctl, frame, "-", -1)
    minus:SetPoint("LEFT", frame, "LEFT", 0, 0)
    local barWidth = max(20, width - valueWidth - 56)
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetSize(barWidth, 14)
    bar:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    bar:EnableMouse(true)
    local fill, thumb
    if looks() then

        local groove = CreateFrame("Frame", nil, bar)
        groove:SetSize(barWidth, 10)
        groove:SetPoint("LEFT", bar, "LEFT", 0, 0)
        Look.Panel(groove, "input")
        fill = inked(groove, "BORDER", "yellow")
        fill:SetPoint("LEFT", bar, "LEFT", RIM, 0)
        fill:SetSize(1, 10 - 2 * RIM)
        thumb = inked(groove, "ARTWORK", "ink")
        thumb:SetSize(8, 14)
        ctl.groove, ctl.knob, ctl.fillStart = groove, inset(inked(groove, "ARTWORK", "white", 1, 1), thumb), RIM
    else
        local track = paint(bar, "BACKGROUND", 0.03, 0.045, 0.06, 1)
        track:SetPoint("LEFT", bar, "LEFT", 0, 0)
        track:SetSize(barWidth, 6)
        fill = paint(bar, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], 0.85)
        fill:SetPoint("LEFT", bar, "LEFT", 0, 0)
        fill:SetSize(1, 6)
        thumb = paint(bar, "ARTWORK", 0.86, 0.90, 0.93, 1)
        thumb:SetSize(6, 14)
    end
    thumb:SetPoint("CENTER", bar, "LEFT", 0, 0)
    local plus = stepButton(ctl, frame, "+", 1)
    plus:SetPoint("LEFT", bar, "RIGHT", 6, 0)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", plus, "RIGHT", 6, 0)
    text:SetJustifyH("LEFT")
    if ctl.groove then Look.Text(text, "number") end
    ctl.minus, ctl.plus, ctl.bar, ctl.barWidth, ctl.fill, ctl.thumb, ctl.text = minus, plus, bar, barWidth, fill, thumb, text
    ctl.parts[1], ctl.parts[2] = minus, plus

    bar:SetScript("OnMouseDown", function(self, mouseButton)
        if mouseButton ~= "LeftButton" or ctl.disabled then return end
        ctl.dragging = true
        dragStep(ctl)
        self:SetScript("OnUpdate", function() dragStep(ctl) end)
    end)
    bar:SetScript("OnMouseUp", function() dragStop(ctl, true) end)
    bar:SetScript("OnHide", function() dragStop(ctl, false) end)
    attachTip(minus, spec.text, spec.tip)
    attachTip(plus, spec.text, spec.tip)
    ctl:Sync()
    return ctl
end

function W.QualityColor(quality)
    local color = type(quality) == "number" and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] or nil
    if type(color) == "table" and color.r then return color.r, color.g, color.b end
    return 1, 1, 1
end

function W.ItemInfo(id)
    if type(id) ~= "number" then return nil end
    local instantIcon
    local instantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local catalog = _G.BayzUICatalogV1
    if catalog and catalog.item then
        local row, status, preview = catalog.item(id)
        if row then
            local ic = row.icon
            if not ic and type(instantFn) == "function" then
                instantIcon = select(5, instantFn(id))
                ic = instantIcon
            end
            return row.name, row.quality, ic
        end
        if status == "pending" then
            if not preview and type(instantFn) == "function" then
                preview = select(5, instantFn(id))
            end
            return nil, nil, preview, status
        end
    end
    if ns.Stats then return (ns.Stats.Brief(id)) end
end

local function stopWaiting(cell)
    if cell.waiting then
        cell.waiting = nil
        cell:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    end
end

local function cellUpdate(cell)
    local id = cell.id
    if id == nil then
        cell.icon:SetTexture(nil)
        cell.name:SetText("")
        return
    end
    if cell.waiting == id or not cell:IsVisible() then return end
    local name, quality, icon, status = W.ItemInfo(id)
    cell.icon:SetTexture(icon or UNKNOWN_ICON)
    if status == "pending" then
        cell.waiting = id
        cell:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        cell.name:SetText(ns.T("불러오는 중…", "Loading…"))
        cell.name:SetTextColor(.65, .65, .65)
        return
    end
    if name then
        cell.loaded = true
        cell.name:SetText(name)
        cell.name:SetTextColor(W.QualityColor(quality))
    else
        cell.name:SetText(cell.failed and ns.T("아이템 정보 없음", "No item data") or ns.T("정보 없음 #", "Unknown #") .. id)
        cell.name:SetTextColor(.65, .65, .65)
    end
end

local function cellSet(cell, id, link)
    if type(id) ~= "number" then id = nil end
    if id ~= cell.id then
        stopWaiting(cell)
        cell.loaded, cell.failed = nil, nil
    end
    cell.id, cell.link = id, id and link or nil
    cellUpdate(cell)
end

function W.Item(parent, spec)
    spec = spec or {}
    local size = spec.size or 18
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetSize(spec.width or 200, spec.height or 20)
    local icon = cell:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    icon:SetPoint("LEFT", cell, "LEFT", 0, 0)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local name = cell:CreateFontString(nil, "ARTWORK", spec.font or "GameFontHighlightSmall")
    name:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    name:SetPoint("RIGHT", cell, "RIGHT", 0, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    cell.icon, cell.name = icon, name
    cell.SetItem = cellSet
    cell:SetScript("OnHide", stopWaiting)
    cell:SetScript("OnEvent", function(self, _, id, success)
        if self.waiting ~= id or self.id ~= id then return end
        stopWaiting(self)
        self.failed = not success
        cellUpdate(self)
    end)

    cell:SetScript("OnShow", function(self)
        if self.id and not self.loaded then cellUpdate(self) end
    end)
    if spec.mouse then
        cell:EnableMouse(true)
        cell:SetScript("OnEnter", function(self)
            if self.id then W.ItemTip(self, self.link or self.id) end
        end)
        cell:SetScript("OnLeave", W.HideTip)
    end
    return cell
end

local List = {}
List.__index = List

local EMPTY = {}
local WHEEL_ROWS, BAR_SPACE, MAX_ROWS = 3, 10, 80
local lists = {}

local function defaultKey(item)
    local kind = type(item)
    if kind == "table" then
        if item.id ~= nil then return item.id end
        return item.key
    end
    if kind == "number" or kind == "string" then return item end
    return nil
end

local function keyAt(list, index)
    local item = list.items[index]
    if item == nil then return nil end
    return list.keyOf(item)
end

local function indexOf(list, key)
    if key == nil then return nil end
    local map = list.index
    if not map then
        map = {}
        local items, keyOf = list.items, list.keyOf
        for i = 1, list.count do
            local k = keyOf(items[i])
            if k ~= nil and map[k] == nil then map[k] = i end
        end
        list.index = map
    end
    return map[key]
end

local function fitRows(list)
    if list.spec.rows then return list.spec.rows end
    local rows = floor(((list.frame:GetHeight() or 0) + 0.5) / list.rowHeight)
    if rows < 0 then return 0 end
    if rows > MAX_ROWS then return MAX_ROWS end
    return rows
end

local function maxOffset(list, rows)
    return max(0, list.count - (rows or fitRows(list)))
end

local function markRow(list, row, on)
    if row.picked == on then return end
    row.picked = on
    local bar = row.bar
    if bar then
        row.pick:SetShown(on)
        bar:SetShown(on)
    elseif not skin("Row", row, on) then
        if on then row.pick:Show() else row.pick:Hide() end
    end
end

local function hoverShow(list, row)
    local spec, item = list.spec, row.item
    if item == nil then return end
    list.hoverKey, list.hoverItem = row.key, item
    if spec.tooltip then
        local value = spec.tooltip(item, row)
        if value ~= nil then W.ItemTip(row, value, spec.tipAnchor) else W.HideTip(row) end
    end
    if spec.onEnter then spec.onEnter(row, item) end
end

local function hoverEnd(list, row)
    local item = list.hoverItem
    list.hover, list.hoverKey, list.hoverItem = nil, nil, nil
    W.HideTip(row)
    if item ~= nil and list.spec.onLeave then list.spec.onLeave(row, item) end
end

local function freeRow(list, row)
    if row.item ~= nil then
        row.item, row.key, row.index = nil, nil, nil
        if list.spec.clear then list.spec.clear(row) end
    end
    if row:IsShown() then row:Hide() end
end

local function makeRow(list, i)
    local frame, spec = list.frame, list.spec
    local row = CreateFrame("Button", nil, frame)
    row:Hide()
    row:SetHeight(list.rowHeight)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(i - 1) * list.rowHeight)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -BAR_SPACE, -(i - 1) * list.rowHeight)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local glow, pick
    if list.look then

        glow = paint(row, "HIGHLIGHT", 1, 1, 1, 0.10)
        pick = inked(row, "BACKGROUND", "orange", 0.18)
        local bar = inked(row, "BACKGROUND", "orange", 1, 2)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        bar:SetWidth(3)
        bar:Hide()
        row.bar = bar
    else
        glow = paint(row, "HIGHLIGHT", 1, 1, 1, 0.07)
        pick = paint(row, "BACKGROUND", ACCENT[1], ACCENT[2], ACCENT[3], 0.16)
    end
    glow:SetAllPoints(row)
    pick:SetAllPoints(row)
    pick:Hide()
    row.pick, row.picked = pick, false
    row:SetScript("OnClick", function(self, mouseButton)
        local item = self.item
        if item == nil then return end
        if mouseButton == "LeftButton" and spec.select ~= false then list:Select(self.key) end
        if spec.onClick then spec.onClick(item, mouseButton, self) end
    end)
    row:SetScript("OnEnter", function(self)
        list.hover = self
        hoverShow(list, self)
    end)
    row:SetScript("OnLeave", function(self)
        if list.hover == self then hoverEnd(list, self) end
    end)
    if spec.create then spec.create(row, list) end
    list.rows[i] = row
    list.made = i
    return row
end

local function drawBar(list, rows)
    local bar, count = list.bar, list.count
    if rows < 1 or count <= rows then
        if bar:IsShown() then bar:Hide() end
        return
    end
    local height = list.frame:GetHeight() or (rows * list.rowHeight)
    local thumb = max(16, height * rows / count)
    if thumb > height then thumb = height end
    local most = count - rows
    local y = most > 0 and (height - thumb) * list.offset / most or 0
    list.thumb:SetHeight(thumb)
    list.thumb:SetPoint("TOP", bar, "TOP", 0, -y)
    list.thumbHeight, list.trackHeight = thumb, height
    if not bar:IsShown() then bar:Show() end
end

function List:Draw()
    local frame = self.frame
    if not frame:IsVisible() then return false end
    self.dirty = false
    Core.Cancel(self)
    local items, count, spec = self.items, self.count, self.spec
    local rows = fitRows(self)
    self.fit = rows
    if count > 0 then
        if self.anchor then

            self.anchor = false
            if self.offset > 0 then
                local at = indexOf(self, self.topKey)
                if at then self.offset = at - 1 end
            end
        end
        local most = max(0, count - rows)
        if self.offset > most then self.offset = most end
        self.topKey = keyAt(self, self.offset + 1)
    end
    local offset, picked, draw = self.offset, self.selectedKey, spec.draw
    for i = 1, rows do
        local index = offset + i
        local item = items[index]
        local row = self.rows[i]
        if item ~= nil and index <= count then
            row = row or makeRow(self, i)
            local key = self.keyOf(item)
            local on = key ~= nil and key == picked
            row.item, row.key, row.index = item, key, index
            markRow(self, row, on)
            if draw then draw(row, item, index, on) end
            if not row:IsShown() then row:Show() end
        elseif row then
            freeRow(self, row)
        end
    end
    for i = rows + 1, self.made do freeRow(self, self.rows[i]) end
    drawBar(self, rows)
    if self.none then
        if count == 0 then self.none:Show() else self.none:Hide() end
    end

    local hover = self.hover
    if hover then
        if hover.item == nil then
            hoverEnd(self, hover)
        elseif (hover.key ~= nil and hover.key ~= self.hoverKey) or (hover.key == nil and hover.item ~= self.hoverItem) then
            self.hover = hover
            hoverShow(self, hover)
        end
    end
    self.draws = self.draws + 1
    return true
end

function List:Refresh()
    self.dirty = true
    if self.frame:IsVisible() then Core.Defer(self, self.run) end
end

function List:Flush()
    if self.dirty then return self:Draw() end
    return false
end

function List:SetItems(items, count)
    if type(items) ~= "table" then items, count = EMPTY, 0 end
    self.items, self.count, self.index = items, count or #items, nil
    self.anchor = true
    self:Refresh()
end

function List:Drop()
    self.items, self.count, self.index = EMPTY, 0, nil
    self.anchor = true
    self.dirty = false
    Core.Cancel(self)
end

function List:Reset()
    self.offset, self.topKey, self.selectedKey, self.anchor = 0, nil, nil, false
end

function List:Count() return self.count end
function List:Rows() return fitRows(self) end
function List:Offset() return self.offset end
function List:Top() return self.topKey end

function List:Selected()
    local key = self.selectedKey
    local at = indexOf(self, key)
    return key, at and self.items[at] or nil
end

function List:RowOf(key)
    if key == nil then return nil end
    for i = 1, self.made do
        local row = self.rows[i]
        if row.item ~= nil and row.key == key then return row end
    end
    return nil
end

function List:Select(key, quiet)
    if key == self.selectedKey then return false end
    self.selectedKey = key

    local draw = self.spec.draw
    for i = 1, self.made do
        local row = self.rows[i]
        if row.item ~= nil then
            local on = key ~= nil and row.key == key
            if on ~= row.picked then
                markRow(self, row, on)
                if draw then draw(row, row.item, row.index, on) end
            end
        end
    end
    if not quiet and self.spec.onSelect then
        local at = indexOf(self, key)
        self.spec.onSelect(key, at and self.items[at] or nil)
    end
    return true
end

local function scrollTo(list, offset)
    local most = maxOffset(list)
    if offset > most then offset = most end
    if offset < 0 then offset = 0 end
    offset = floor(offset + 0.5)
    if offset == list.offset then return false end
    list.offset = offset
    list.topKey = keyAt(list, offset + 1)
    list.anchor = false
    return true
end

function List:ScrollBy(rows)
    if self.count == 0 then return false end
    if not scrollTo(self, self.offset + rows) then return false end
    self:Refresh()
    return true
end

function List:ScrollTo(key)
    local at = indexOf(self, key)
    if not at then return false end
    local rows = fitRows(self)
    local offset = self.offset
    if at <= offset then
        offset = at - 1
    elseif at > offset + rows then
        offset = at - rows
    end
    if scrollTo(self, offset) then self:Refresh() end
    return true
end

local function listHidden(list)
    Core.Cancel(list)
    list.bar:SetScript("OnUpdate", nil)
    list.dragging = nil
    local hover = list.hover
    if hover then hoverEnd(list, hover) end
    for i = 1, list.made do freeRow(list, list.rows[i]) end
    if list.count > 0 then list.dirty = true end
end

local function barDrag(list)
    local _, y = GetCursorPosition()
    local bar = list.bar
    local scale, top = bar:GetEffectiveScale(), bar:GetTop()
    local height, thumb = list.trackHeight, list.thumbHeight
    if not (y and top and scale and scale > 0 and height and thumb) or height <= thumb then return end
    local part = (top - y / scale - thumb / 2) / (height - thumb)
    if part < 0 then part = 0 elseif part > 1 then part = 1 end
    if scrollTo(list, part * maxOffset(list)) then list:Draw() end
end

local function windowOf(frame)
    local at, guard = frame, 0
    while at and guard < 30 do
        local win = at.bgfWindow
        if win then return win end
        at, guard = at:GetParent(), guard + 1
    end
    return nil
end

function W.List(parent, spec)
    local list = setmetatable({
        spec = spec, items = EMPTY, count = 0, offset = 0, rows = {}, made = 0, draws = 0,
        rowHeight = spec.rowHeight or 22, keyOf = spec.key or defaultKey, dirty = false, anchor = false,
    }, List)
    local frame = CreateFrame("Frame", nil, parent)
    list.frame = frame
    list.look = looks() or nil
    if spec.rows then frame:SetHeight(spec.rows * list.rowHeight) end
    list.run = function()
        if list.dirty then list:Draw() end
    end

    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        local speed = IsShiftKeyDown and IsShiftKeyDown() and 4 or 1
        list:ScrollBy(-(tonumber(delta) or 0) * WHEEL_ROWS * speed)
    end)
    frame:SetScript("OnShow", function()
        if list.dirty then list:Draw() end
    end)
    frame:SetScript("OnHide", function() listHidden(list) end)
    frame:SetScript("OnSizeChanged", function()
        if list.count > 0 then list:Refresh() end
    end)

    local bar = CreateFrame("Frame", nil, frame)
    bar:Hide()
    bar:SetWidth(8)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bar:EnableMouse(true)
    local track, thumb
    if list.look then

        list.track = Look.Panel(bar, "input")
        thumb = inked(bar, "ARTWORK", "ink")
        thumb:SetWidth(8)
        list.knob = inset(inked(bar, "ARTWORK", "blue", 1, 1), thumb)
    else
        track = bar:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("TOP", bar, "TOP", 0, 0)
        track:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
        track:SetWidth(8)
        thumb = bar:CreateTexture(nil, "ARTWORK")
        thumb:SetWidth(6)
    end
    thumb:SetHeight(16)
    thumb:SetPoint("TOP", bar, "TOP", 0, 0)
    if track and not skin("Scroll", track, thumb) then
        track:SetColorTexture(0.02, 0.03, 0.04, 0.9)
        thumb:SetColorTexture(0.45, 0.60, 0.72, 1)
    end
    list.bar, list.thumb = bar, thumb
    bar:SetScript("OnMouseDown", function(self, mouseButton)
        if mouseButton ~= "LeftButton" then return end
        list.dragging = true
        barDrag(list)
        self:SetScript("OnUpdate", function() barDrag(list) end)
    end)
    bar:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        list.dragging = nil
    end)
    bar:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        list.dragging = nil
    end)

    if spec.empty then
        local none = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        none:SetPoint("CENTER", frame, "CENTER", 0, 0)
        label(none, spec.empty)
        none:Hide()
        list.none = none
    end

    local win = spec.window or windowOf(parent)
    if win and win.lists then win.lists[#win.lists + 1] = list end
    lists[#lists + 1] = list
    return list
end

local function padCall(name, ...)
    local lib = _G.BayzUI_GamePad
    local fn = type(lib) == "table" and lib[name] or nil
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local MENU_ROW = 20
local menu = {}
W.menu = menu

local function menuOutside()
    local frame, owner = menu.frame, menu.owner
    if not frame or not frame:IsShown() then return end
    if frame:IsMouseOver() or (owner and owner:IsMouseOver()) then return end
    W.CloseMenu()
end

local function entryOn(entry)
    local on = entry.checked
    if type(on) == "function" then on = on(entry) end
    return on and true or false
end

local function menuPick(entry)
    if entry.disabled then return end
    local onPick = menu.onPick
    if not entry.stay then W.CloseMenu() end
    if entry.pick then entry.pick(entry) end
    if onPick then onPick(entry) end
    if entry.stay and menu.list and menu.frame:IsShown() then menu.list:Refresh() end
end

local function menuBuild()
    local frame = W.Panel(UIParent)
    frame:Hide()
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    menu.frame = frame
    local list = W.List(frame, {
        rowHeight = MENU_ROW, select = false,
        key = function(entry) return entry.key end,
        create = function(row)
            local mark = row:CreateTexture(nil, "ARTWORK")
            mark:SetSize(14, 14)
            mark:SetPoint("LEFT", row, "LEFT", 3, 0)
            mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            text:SetPoint("LEFT", row, "LEFT", 20, 0)
            text:SetPoint("RIGHT", row, "RIGHT", -2, 0)
            text:SetJustifyH("LEFT")
            text:SetWordWrap(false)
            row.mark, row.text = mark, text
        end,
        draw = function(row, entry)
            row.text:SetText(textOf(entry.text) or "")
            if entry.disabled then
                row.text:SetTextColor(0.5, 0.5, 0.5)
            else
                row.text:SetTextColor(1, 1, 1)
            end
            if entryOn(entry) then row.mark:Show() else row.mark:Hide() end
        end,
        onClick = menuPick,
    })
    list.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    list.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
    menu.list = list
    frame:SetScript("OnHide", function()
        Core.Off("GLOBAL_MOUSE_DOWN", menuOutside)
        menu.owner, menu.onPick = nil, nil
        list:Drop()
    end)
    return frame
end

local function menuPad()
    if menu.padDone then return end
    menu.padDone = padCall("RegisterWindow", menu.frame, { modal = true, close = function() W.CloseMenu() end })
end

function W.MenuOwner()
    if menu.frame and menu.frame:IsShown() then return menu.owner end
    return nil
end

function W.CloseMenu()
    local frame = menu.frame
    if frame and frame:IsShown() then frame:Hide() end
end

local function menuOwnerHidden(self)
    if menu.owner == self then W.CloseMenu() end
end

function W.OpenMenu(owner, entries, onPick, opts)
    if W.MenuOwner() == owner then
        W.CloseMenu()
        return false
    end
    W.CloseMenu()
    if type(entries) ~= "table" or #entries == 0 then return false end
    opts = opts or EMPTY
    local frame = menu.frame or menuBuild()
    menuPad()
    local rows = min(#entries, opts.maxRows or 12)
    local width = opts.width or max(120, floor(owner:GetWidth() or 0))
    local height = rows * MENU_ROW + 8
    frame:SetSize(width, height)

    local scale = (owner:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local bottom, left = owner:GetBottom(), owner:GetLeft()
    local up = bottom ~= nil and bottom * scale - height - 2 < 0
    local back = left ~= nil and left * scale + width > (UIParent:GetWidth() or 0)
    local side = back and "RIGHT" or "LEFT"
    frame:ClearAllPoints()
    if up then
        frame:SetPoint("BOTTOM" .. side, owner, "TOP" .. side, 0, 2)
    else
        frame:SetPoint("TOP" .. side, owner, "BOTTOM" .. side, 0, -2)
    end
    menu.up, menu.back = up, back

    menu.owner, menu.onPick = owner, onPick
    if not owner.bgfMenuHook then
        owner.bgfMenuHook = true
        owner:HookScript("OnHide", menuOwnerHidden)
    end
    frame:Show()
    frame:Raise()
    menu.list:Reset()
    menu.list:SetItems(entries)
    menu.list:Flush()
    Core.On("GLOBAL_MOUSE_DOWN", menuOutside)
    return true
end

local function menuEntries(spec)
    local items = spec.items
    if type(items) == "function" then items = items() end
    return type(items) == "table" and items or EMPTY
end

local function menuSync(self)
    local spec = self.spec
    local value
    if spec.get then value = spec.get() end
    local shown
    for _, entry in ipairs(menuEntries(spec)) do
        if entry.value == value then
            shown = entry.text
            break
        end
    end
    if spec.label then shown = spec.label(value, shown) end
    label(self.text, shown)
end

function W.Menu(parent, spec)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(spec.width or 140, spec.height or 22)
    button.spec = spec
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", button, "LEFT", 8, 0)
    text:SetPoint("RIGHT", button, "RIGHT", -20, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    button.text = text
    drawButton(button, spec.tone)
    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", button, "RIGHT", -5, -2)
    arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    button.Sync = menuSync
    button:SetScript("OnClick", function(self)
        local value
        if spec.get then value = spec.get() end
        local entries = {}
        for i, entry in ipairs(menuEntries(spec)) do
            local copy = {}
            for k, v in pairs(entry) do copy[k] = v end
            copy.key = i
            if copy.checked == nil then copy.checked = entry.value == value end
            entries[i] = copy
        end
        W.OpenMenu(self, entries, function(entry)
            if spec.set then spec.set(entry.value, entry) end
            menuSync(self)
        end, { width = spec.menuWidth, maxRows = spec.maxRows })
    end)
    attachTip(button, spec.title, spec.tip)
    menuSync(button)
    return button
end

local Window = {}
Window.__index = Window

local windows = {}
W.windows = windows

local function fit(frame)
    local left, bottom, width, height = frame:GetRect()
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    if not (left and bottom and width and height and screenW and screenH) then return false end
    local scale = frame:GetScale()
    if not scale or scale <= 0 then scale = 1 end
    local l, b, w, h = left * scale, bottom * scale, width * scale, height * scale
    local dx, dy = 0, 0
    if l < 0 or w >= screenW then dx = -l elseif l + w > screenW then dx = screenW - (l + w) end

    if b + h > screenH or h >= screenH then dy = screenH - (b + h) elseif b < 0 then dy = -b end
    if dx == 0 and dy == 0 then return false end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (l + dx) / scale, (b + dy) / scale)
    return true
end
W.Fit = fit

local function validPlace(place)
    return type(place) == "table" and POINTS[place[1]] == true and POINTS[place[2]] == true
        and type(place[3]) == "number" and type(place[4]) == "number"
end
W.ValidPlace = validPlace

local CENTER = { "CENTER", "CENTER", 0, 0 }

local function place(win)
    local frame, spec = win.frame, win.spec
    local saved = spec.posKey and ns.db and ns.db[spec.posKey] or nil
    local at = validPlace(saved) and saved or (validPlace(spec.default) and spec.default) or CENTER
    frame:ClearAllPoints()
    frame:SetPoint(at[1], UIParent, at[2], at[3], at[4])
    fit(frame)
end

local function savePlace(win)
    local frame, key = win.frame, win.spec.posKey
    if not (frame and key and ns.db) then return end
    local point, anchor, relPoint, x, y = frame:GetPoint(1)
    if POINTS[point] and (anchor == nil or anchor == UIParent) and Core.Num(x) and Core.Num(y) then
        ns.db[key] = { point, POINTS[relPoint] and relPoint or point, x, y }
        return
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then ns.db[key] = { "TOPLEFT", "BOTTOMLEFT", left, top } end
end

local function saveSize(win)
    local frame, resize = win.frame, win.spec.resize
    if not (frame and resize and ns.db) then return end
    local width, height = frame:GetWidth(), frame:GetHeight()
    if not (width and height) then return end
    if resize.key then ns.db[resize.key] = { floor(width + 0.5), floor(height + 0.5) } end
    if resize.heightKey then ns.db[resize.heightKey] = floor(height + 0.5) end
end

local function clampSize(resize, width, height)
    if resize.minW and width < resize.minW then width = resize.minW end
    if resize.maxW and width > resize.maxW then width = resize.maxW end
    if resize.minH and height < resize.minH then height = resize.minH end
    if resize.maxH and height > resize.maxH then height = resize.maxH end
    return width, height
end

local function stopMoving(win)
    if not win.moving then return end
    win.moving = nil
    local frame = win.frame
    frame:StopMovingOrSizing()
    frame:SetUserPlaced(false)
    saveSize(win)
    savePlace(win)
end

function Window:ApplyAlpha()
    local frame, key = self.frame, self.spec.alphaKey
    if not (frame and key) then return end
    local alpha = ns.db and tonumber(ns.db[key]) or self.spec.alpha or 0.92
    if alpha < 0.3 then alpha = 0.3 elseif alpha > 1 then alpha = 1 end
    if self.lookPanel then
        self.bg:SetAlpha(alpha)
        return
    end
    local ok, done = skin("WindowAlpha", frame, alpha)
    if not (ok and done) and self.bg then self.bg:SetAlpha(alpha) end
end

local function padRegister(win)
    if win.padDone then return end
    win.padDone = padCall("RegisterWindow", win.frame, {
        modal = win.spec.modal and true or nil,
        close = function() win:Close() end,
    })
    if win.padDone then padCall("KeepOnScreen", win.frame) end
end

local function opened(win)
    local spec = win.spec
    win.open = true
    padRegister(win)
    win:ApplyAlpha()
    if spec.topics then
        for i = 1, #spec.topics do Core.Listen(spec.topics[i], win.notice) end
    end
    if spec.alphaKey then Core.Listen("look", win.look) end
    if spec.events then
        for event, fn in pairs(spec.events) do Core.On(event, fn) end
    end
    if spec.onShow then Core.Call(spec.onShow, win) end
    win:RefreshNow()
end

local function closed(win)
    local spec = win.spec
    win.open = false
    stopMoving(win)
    Core.Cancel(win)
    if spec.topics then
        for i = 1, #spec.topics do Core.Unlisten(spec.topics[i], win.notice) end
    end
    if spec.alphaKey then Core.Unlisten("look", win.look) end
    if spec.events then
        for event, fn in pairs(spec.events) do Core.Off(event, fn) end
    end
    for i = 1, #win.lists do win.lists[i]:Drop() end
    local owner = W.MenuOwner()
    if owner and windowOf(owner) == win then W.CloseMenu() end
    if spec.onHide then Core.Call(spec.onHide, win) end
end

local function lookWindow(win, frame)
    local panel = Look.Panel(frame, "window")
    if Look and Look.WindowRim then Look.WindowRim(frame) end
    win.lookPanel, win.bg = panel, panel.ground
    if win.spec.alphaKey then
        panel.edge:Hide()
        local r, g, b = Look.Color("ink")
        win.rim = edges(frame, "BACKGROUND", r, g, b, 1, RIM)
    end
end

local function lookGrip(grip)
    local dots = {}
    for row = 0, 2 do
        for column = 0, 2 - row do
            local dot = inked(grip, "OVERLAY", "gray")
            dot:SetSize(3, 3)
            dot:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -(1 + column * 5), 1 + row * 5)
            dots[#dots + 1] = dot
        end
    end
    grip.dots = dots
end

local function build(win)
    local spec = win.spec
    local frame = CreateFrame("Frame", spec.name, UIParent)
    frame:Hide()
    win.frame = frame
    frame.bgfWindow = win
    frame:SetFrameStrata(spec.strata or "HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)

    local width, height = spec.width or 400, spec.height or 300
    local resize = spec.resize
    if resize then
        local saved = ns.db and ((resize.key and ns.db[resize.key]) or (resize.heightKey and ns.db[resize.heightKey])) or nil
        if type(saved) == "table" then
            width, height = tonumber(saved[1]) or width, tonumber(saved[2]) or height
        elseif type(saved) == "number" then
            height = saved
        end
        width, height = clampSize(resize, width, height)
    end
    frame:SetSize(width, height)

    local look = looks()
    if look then
        lookWindow(win, frame)
    elseif not skin("Window", frame) then
        local bg = paint(frame, "BACKGROUND", 0.055, 0.07, 0.09, 1)
        bg:SetAllPoints(frame)
        win.bg = bg
        edges(frame, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
    end

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        win.moving = true
        frame:StartMoving()
    end)
    header:SetScript("OnDragStop", function() stopMoving(win) end)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", header, "LEFT", 16, 0)
    icon:SetTexture(spec.icon or ICON)
    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    title:SetPoint("RIGHT", header, "RIGHT", -34, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    header.title, header.icon = title, icon
    local line = header:CreateTexture(nil, "ARTWORK")
    local edge = look and RIM or 1
    line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", edge, 0)
    line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -edge, 0)
    line:SetHeight(1)
    if look then

        local band = inked(header, "BACKGROUND", "ink", 1, 1)
        band:SetPoint("TOPLEFT", header, "TOPLEFT", RIM, -RIM)
        band:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -RIM, 0)
        line:SetColorTexture(Look.Color("orange"))
        line:SetHeight(3)
        Look.Text(title)
        title:SetTextColor(1, 1, 1)
    elseif not skin("Header", header, line) then
        local band = paint(header, "BACKGROUND", 0.03, 0.045, 0.06, 1, 1)
        band:SetPoint("TOPLEFT", header, "TOPLEFT", 1, -1)
        band:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -1, 0)
        line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
    end
    win.header, win.title = header, title
    label(title, spec.title)

    local close = W.Button(header, { text = "X", width = 22, height = 20, tone = "red",
        onClick = function() win:Close() end })
    close:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    win.close = close
    if Look and Look.ControlIcon then Look.ControlIcon(close, "close", 14, close.text, true) end

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -(HEADER + PAD))
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, PAD)
    win.body = body

    if resize then
        frame.__bzHasResizeGrip = true
        frame:SetResizable(true)
        frame:SetResizeBounds(resize.minW or width, resize.minH or height, resize.maxW or width, resize.maxH or height)
        local grip = CreateFrame("Frame", nil, frame)
        grip:SetSize(16, 16)
        grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
        grip:EnableMouse(true)
        local pad = rawget(_G, "BayzUI_GamePad")
        if pad and type(pad.StyleResizeGrip) == "function" then
            pad.StyleResizeGrip(grip, frame, -2, 2)
        else
            for row = 0, 2 do
                for column = 0, 2 - row do
                    local dot = paint(grip, "OVERLAY", 0.69, 0.75, 0.80, 0.85)
                    dot:SetSize(3, 3)
                    dot:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -(1 + column * 5), 1 + row * 5)
                end
            end
        end
        grip:SetScript("OnMouseDown", function(_, mouseButton)
            if mouseButton ~= "LeftButton" then return end
            win.moving = true
            local gp = rawget(_G, "BayzUI_GamePad")
            if gp and type(gp.AnchorTopLeft) == "function" then gp.AnchorTopLeft(frame) end
            frame:StartSizing("BOTTOMRIGHT")
        end)
        grip:SetScript("OnMouseUp", function() stopMoving(win) end)
        win.grip = grip
    end

    frame:SetScript("OnShow", function() opened(win) end)
    frame:SetScript("OnHide", function() closed(win) end)
    if resize then

        frame:SetScript("OnSizeChanged", function()
            if not win.open then return end
            for i = 1, #win.lists do win.lists[i]:Refresh() end
        end)
    end
    if spec.esc ~= false and type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = spec.name
    end
    place(win)
    if spec.build then Core.Call(spec.build, win, frame, body) end
    padRegister(win)
    return frame
end

function Window:IsOpen() return self.open end

function Window:Open()
    local frame = self.frame or build(self)
    if frame:IsShown() then
        frame:Raise()
        return frame
    end
    fit(frame)
    frame:Show()
    return frame
end

function Window:Close()
    local frame = self.frame
    if frame and frame:IsShown() then frame:Hide() end
end

function Window:Toggle()
    if self.frame and self.frame:IsShown() then
        self:Close()
        return false
    end
    self:Open()
    return true
end

function Window:RefreshNow()
    Core.Cancel(self)
    if not self.open then return false end
    local refresh = self.spec.refresh
    if refresh then Core.Call(refresh, self) end

    for i = 1, #self.lists do self.lists[i]:Flush() end
    self.refreshes = self.refreshes + 1
    return true
end

function Window:Refresh()
    if not self.open then return false end
    Core.Defer(self, self.run)
    return true
end

function Window:SetTitle(ko, en, ...)
    self.spec.title = (type(ko) == "table" or en == nil) and ko or { ko, en, ... }
    if self.title then label(self.title, self.spec.title) end
end

function Window:ResetPlace()
    local spec = self.spec
    if ns.db and spec.posKey then Core.FirstPlace(ns.db, spec.posKey) end
    if self.frame then place(self) end
end

function W.Window(spec)
    local win = setmetatable({ spec = spec, name = spec.name, lists = {}, open = false, refreshes = 0 }, Window)
    win.run = function()
        if win.open then win:RefreshNow() end
    end
    win.notice = function(topic, ...)
        local notice = spec.notice
        if notice and notice(win, topic, ...) == false then return end
        win:Refresh()
    end
    win.look = function() win:ApplyAlpha() end
    windows[spec.name] = win
    return win
end

Core.Listen("language", function()
    W.CloseMenu()
    for region, entry in pairs(labels) do write(region, entry) end
    for _, win in pairs(windows) do
        if win.open then win:Refresh() end
    end
    for i = 1, #lists do
        local list = lists[i]
        if list.frame:IsVisible() and list.count > 0 then list:Refresh() end
    end
end)
