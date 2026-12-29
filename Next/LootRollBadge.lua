local ADDON, ns = ...

local type, tonumber, pcall, rawget, setmetatable = type, tonumber, pcall, rawget, setmetatable
local floor, min, format, concat, sort = math.floor, math.min, string.format, table.concat, table.sort

local Core = ns.Core
local Badge = {}
ns.LootRollBadge = Badge

Core.Defaults({ lootRollBadge = true })

local MAX_ROLL_FRAMES = 4
local COLOR = {
    upgrade   = { 0.30, 0.92, 0.50 },
    wish      = { 1.00, 0.82, 0.25 },
    same      = { 0.56, 0.80, 0.98 },
    downgrade = { 0.72, 0.74, 0.78 },
    unusable  = { 0.88, 0.44, 0.44 },
}
local badges = setmetatable({}, { __mode = "k" })
local hookedFrames = setmetatable({}, { __mode = "k" })
local wired = false

local function safeItemID(linkOrID)
    local n = Core.Num(linkOrID)
    if n and n > 0 then return n end
    local s = Core.Str(linkOrID)
    if s then
        local m = s:match("item:(%d+)")
        return m and tonumber(m) or nil
    end
    return nil
end

local function formatDelta(best)
    if not best then return nil, 0 end
    if best.same then
        return ns.T("착용 중", "Equipped"), 0, true
    end
    if best.percent ~= nil then
        local pct = floor(best.percent + 0.5)
        if pct > 300 then
            return "+300%+ ▲", 301, false
        elseif pct > 0 then
            return format("+%d%% ▲", pct), pct, false
        elseif pct < 0 then
            if pct < -99 then pct = -99 end
            return format("%d%%", pct), pct, false
        end
        return "0%", 0, false
    end
    if (best.prior or 0) <= 0 and (best.delta or 0) > 0 then
        return "+" .. ns.T("빈 슬롯", "Empty slot") .. " ▲", 100, false
    end
    if (best.delta or 0) > 0 then
        return "+▲", 1, false
    end
    return "0%", 0, false
end

function Badge.Evaluate(linkOrID)
    local db = ns.db
    if db and db.lootRollBadge == false then return nil end
    local player = ns.player
    local class = player and player.class
    local Rules, Compare, Score = ns.Rules, ns.Compare, ns.Score
    if not (class and Rules and Rules.specs and Rules.specs[class] and Compare and Compare.Item) then
        return nil
    end

    local key = Core.Str(linkOrID) or Core.Num(linkOrID)
    if not key then return nil end

    local specs = Rules.specs[class]
    local activeSpec = (Score and type(Score.Active) == "function" and Score.Active()) or 1
    local entries = {}
    local anyReady, anyBlocked, anyEquip, allSame = false, false, false, true
    local itemID = safeItemID(key)

    for i = 1, #specs do
        local res = Compare.Item(key, { spec = i })
        if res then
            anyEquip = true
            if res.item and res.item.id then itemID = res.item.id end
            if res.ready then anyReady = true end
            if res.blocked then anyBlocked = true end
            if res.best then
                local label, numPct, isSame = formatDelta(res.best)
                if not isSame then allSame = false end
                entries[#entries + 1] = {
                    specIndex = i,
                    spec = Core.Str(res.spec) or "",
                    active = (i == activeSpec),
                    delta = res.best.delta or 0,
                    pct = numPct,
                    same = isSame,
                    ready = res.ready == true,
                    label = label,
                }
            end
        end
    end

    if not anyEquip then return nil end

    local wish = (itemID and ns.IsReviewWish and ns.IsReviewWish(itemID)) and true or false
    if not anyReady and anyBlocked and #entries == 0 then
        local c = COLOR.unusable
        return {
            kind = "unusable",
            text = (wish and "★ " or "") .. ns.T("착용 불가", "Unusable"),
            r = c[1], g = c[2], b = c[3],
            wish = wish,
            entries = entries,
        }
    end
    if #entries == 0 then return nil end

    sort(entries, function(a, b)
        if a.active ~= b.active then return a.active end
        if a.pct ~= b.pct then return a.pct > b.pct end
        return a.specIndex < b.specIndex
    end)

    local bestPct = entries[1].pct
    for i = 2, #entries do
        if entries[i].pct > bestPct then bestPct = entries[i].pct end
    end

    local kind
    if not anyReady then
        kind = "unusable"
    elseif wish then
        kind = "wish"
    elseif allSame then
        kind = "same"
    elseif bestPct > 0 then
        kind = "upgrade"
    else
        kind = "downgrade"
    end

    local parts = {}
    local shown = min(#entries, 2)
    for i = 1, shown do
        local e = entries[i]
        if #specs == 1 or e.spec == "" then
            parts[#parts + 1] = e.label
        else
            parts[#parts + 1] = e.spec .. " " .. e.label
        end
    end
    local summary = concat(parts, " · ")
    if wish then summary = "★ " .. summary end
    if not anyReady then
        summary = ns.T("착용 불가", "Unusable") .. " · " .. summary
    end

    local c = COLOR[kind] or COLOR.downgrade
    return {
        kind = kind,
        text = summary,
        r = c[1], g = c[2], b = c[3],
        wish = wish,
        entries = entries,
    }
end

local function ensurePill(frame)
    local pill = badges[frame]
    if pill then return pill end
    if type(CreateFrame) ~= "function" then return nil end
    local ok, f = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
    if not ok or not f then
        ok, f = pcall(CreateFrame, "Frame", nil, frame)
    end
    if not ok or not f then return nil end
    f:SetHeight(19)
    f:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 4, -2)
    f:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -4, -2)
    if f.EnableMouse then f:EnableMouse(false) end
    if f.SetBackdrop then
        pcall(f.SetBackdrop, f, {
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        pcall(f.SetBackdropColor, f, 0.06, 0.08, 0.11, 0.92)
        pcall(f.SetBackdropBorderColor, f, 0.25, 0.31, 0.39, 0.90)
    end
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", 6, 0)
    fs:SetPoint("RIGHT", -6, 0)
    if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    f.text = fs
    f:Hide()
    badges[frame] = f
    return f
end

function Badge.RefreshFrame(frame)
    if type(frame) ~= "table" then return false end
    local pill = badges[frame]
    if not (ns.db and ns.db.lootRollBadge ~= false) then
        if pill then pill:Hide() end
        return false
    end
    local shown = type(frame.IsShown) == "function" and frame:IsShown()
    local rollID = Core.Num(frame.rollID)
    if not shown or not rollID then
        if pill then pill:Hide() end
        return false
    end
    local getLink = rawget(_G, "GetLootRollItemLink")
    if type(getLink) ~= "function" then
        if pill then pill:Hide() end
        return false
    end
    local ok, link = pcall(getLink, rollID)
    link = ok and Core.Str(link) or nil
    if not link then
        if pill then pill:Hide() end
        return false
    end
    local info = Badge.Evaluate(link)
    if not info then
        if pill then pill:Hide() end
        return false
    end
    pill = ensurePill(frame)
    if not pill then return false end
    pill.text:SetText(info.text)
    pill.text:SetTextColor(info.r, info.g, info.b)
    if pill.SetBackdropBorderColor then
        pcall(pill.SetBackdropBorderColor, pill, info.r * 0.7, info.g * 0.7, info.b * 0.7, 0.92)
    end
    pill:Show()
    return true
end

function Badge.AttachFrame(frame)
    if type(frame) ~= "table" or hookedFrames[frame] then return end
    hookedFrames[frame] = true
    if type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", function(self) Badge.RefreshFrame(self) end)
        pcall(frame.HookScript, frame, "OnHide", function(self)
            local p = badges[self]
            if p then p:Hide() end
        end)
    end
end

function Badge.RefreshAll()
    for i = 1, MAX_ROLL_FRAMES do
        local frame = rawget(_G, "GroupLootFrame" .. i)
        if type(frame) == "table" then
            Badge.AttachFrame(frame)
            Badge.RefreshFrame(frame)
        end
    end
end

local function anyRollShown()
    for i = 1, MAX_ROLL_FRAMES do
        local frame = rawget(_G, "GroupLootFrame" .. i)
        if type(frame) == "table" and type(frame.IsShown) == "function" and frame:IsShown() then
            return true
        end
    end
    return false
end

local function deferredRefresh()
    Core.Defer("loot-roll-badge", Badge.RefreshAll)
end

local function deferredRefreshIfShown()
    if anyRollShown() then Core.Defer("loot-roll-badge", Badge.RefreshAll) end
end

-- The record itself lives in Next/RollLog.lua.
function Badge.IsHistoryOpen() return ns.RollLog ~= nil and ns.RollLog.IsOpen() end
function Badge.OpenHistory() return ns.RollLog and ns.RollLog.Open() or nil end
function Badge.CloseHistory() if ns.RollLog then ns.RollLog.Close() end end
function Badge.ToggleHistory() return ns.RollLog ~= nil and ns.RollLog.Toggle() end

local function wire()
    if wired then return end
    wired = true
    if type(hooksecurefunc) == "function" then
        if type(rawget(_G, "GroupLootFrame_OnShow")) == "function" then
            pcall(hooksecurefunc, "GroupLootFrame_OnShow", function(self)
                Badge.AttachFrame(self)
                Badge.RefreshFrame(self)
            end)
        end
    end
    Core.On("START_LOOT_ROLL", deferredRefresh)
    Core.On("CANCEL_LOOT_ROLL", deferredRefresh)
    Core.On("PLAYER_ENTERING_WORLD", deferredRefresh)
    Core.Listen("outfit", deferredRefreshIfShown)
    Core.Listen("spec", deferredRefreshIfShown)
    Core.Listen("score", deferredRefreshIfShown)
    Core.Listen("tooltip", deferredRefreshIfShown)
    Core.Listen("wishlist", deferredRefreshIfShown)
    Core.Listen("item", deferredRefreshIfShown)
    Core.Listen("language", deferredRefreshIfShown)
    Badge.RefreshAll()
end

Core.Ready(wire)
