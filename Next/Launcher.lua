local ADDON, ns = ...

local type = type

local Core = ns.Core
local L = {}
ns.Launcher = L

local NAME = "BayzUIBestGearLauncher"
local TITLE = "BayzUI - Best Gear"
local SIZE = 36
local FIRST = { "TOPLEFT", "TOPLEFT", 40, -200 }
local POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local icon

local function place()
    local saved = ns.db and ns.db.iconPos
    local gp = rawget(_G, "BayzUI_GamePad")
    if type(saved) == "table" and POINTS[saved[1]] and POINTS[saved[2]]
        and type(saved[3]) == "number" and type(saved[4]) == "number" then
        if gp and gp.MarkLauncherCustom then gp.MarkLauncherCustom(icon) end
        icon:ClearAllPoints()
        icon:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
        local widgets = ns.Widgets
        if widgets and widgets.Fit then widgets.Fit(icon) end
        return
    end
    if gp and gp.PlaceLauncherDefault then
        gp.PlaceLauncherDefault(icon, ns.db and ns.db.firstLayout)
        return
    end
    icon:ClearAllPoints()
    icon:SetPoint(FIRST[1], UIParent, FIRST[2], FIRST[3], FIRST[4])
    local widgets = ns.Widgets
    if widgets and widgets.Fit then widgets.Fit(icon) end
end

local function stopMoving(self)
    self = self or icon
    if not self or (not self.moving and not self.dragging) then return end
    local gp = rawget(_G, "BayzUI_GamePad")
    if gp and gp.EndLauncherDrag then
        gp.EndLauncherDrag(self)
    end
end

local function clicked(_, mouseButton)
    if mouseButton == "RightButton" then
        local options = ns.Options
        if type(options) == "table" and type(options.Toggle) == "function" then options.Toggle() end
        return
    end
    local main = ns.Window
    if type(main) == "table" and type(main.Toggle) == "function" then main.Toggle() end
end

local function entered(self)
    local tip = GameTooltip
    local own = ns.Widgets and ns.Widgets.OwnTip
    if own then own(tip, self, "ANCHOR_RIGHT") else tip:SetOwner(self, "ANCHOR_RIGHT") end
    tip:AddLine(TITLE, 1, 0.827, 0.373)
    tip:AddLine(ns.T("왼쪽 클릭: 추천 장비 창 열기/닫기", "Left-click: open/close gear guide"), 1, 1, 1)
    tip:AddLine(ns.T("오른쪽 클릭: 설정 열기/닫기", "Right-click: open/close settings"), 1, 1, 1)
    tip:AddLine(ns.T("드래그: 아이콘 위치 이동", "Drag: move icon"), 0.7, 0.7, 0.7)
    tip:Show()
end

local function left(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function make()
    icon = CreateFrame("Button", NAME, UIParent)
    icon:Hide()
    icon:SetSize(SIZE, SIZE)
    icon:SetFrameStrata("MEDIUM")
    icon:SetMovable(true)
    icon:SetClampedToScreen(true)
    icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    icon:RegisterForDrag("LeftButton")
    local art = icon:CreateTexture(nil, "ARTWORK")
    art:SetAllPoints(icon)
    art:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
    icon.art = art
    icon.icon = art
    local glow = icon:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints(icon)
    glow:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\icon")
    glow:SetBlendMode("ADD")
    glow:SetAlpha(0.35)
    icon.hl = glow
    local gp = rawget(_G, "BayzUI_GamePad")
    if gp and gp.RegisterLauncher then
        gp.RegisterLauncher(icon, 1, {
            save = function(x, y)
                if ns.db then
                    ns.db.iconPos = { "CENTER", "BOTTOMLEFT", x, y }
                end
            end,
            reset = function()
                if ns.db then ns.db.iconPos = nil end
            end,
        })
    end
    icon:SetScript("OnClick", function(self, mouseButton)
        if self.dragging or self.moving then return end
        clicked(self, mouseButton)
    end)
    icon:SetScript("OnEnter", entered)
    icon:SetScript("OnLeave", left)
    icon:SetScript("OnDragStart", function(self)
        left(self)
        local g = rawget(_G, "BayzUI_GamePad")
        if g and g.BeginLauncherDrag then
            g.BeginLauncherDrag(self)
        end
    end)
    icon:SetScript("OnDragStop", stopMoving)
    icon:HookScript("OnHide", function(self)
        stopMoving(self)
        left(self)
    end)
    return icon
end

function L.Frame() return icon end

function L.Update()
    local db = ns.db
    if not db then return end
    if db.iconShown == false then
        if icon and icon:IsShown() then icon:Hide() end
        return
    end
    if not icon then make() end
    if not icon.moving then place() end
    if not icon:IsShown() then icon:Show() end
end

function L.ResetPlace()
    if ns.db then ns.db.iconPos = nil end
    if icon then place() end
end

Core.Listen("icon", L.Update)
Core.Ready(L.Update)
