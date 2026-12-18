local _, ns = ...
local type, pairs, ipairs, tonumber, tostring, pcall, rawget = type, pairs, ipairs, tonumber, tostring, pcall, rawget
local floor, max, min, format, sort, concat = math.floor, math.max, math.min, string.format, table.sort, table.concat

local Core = ns.Core
local Forever = {}
ns.Forever = Forever

Forever.HP_PER_STAM = 15

Forever.BIOMES = {
    "forest", "desert", "tundra", "swamp", "cavern", "city",
    "mountain", "plains", "coast", "plaguelands", "volcanic",
}
Forever.CREATURE_TYPES = {
    "beast", "demon", "dragonkin", "elemental", "giant", "humanoid", "undead", "mechanical", "orc",
}
Forever.SKYBORNE_RACE_IDS = { [95] = true, [96] = true }
Forever.BLACKLIST_KINDS = { "raid", "pvp", "worldBoss", "boe", "craft", "rep", "quest" }

Core.Defaults({
    foreverBiome = "auto",
    foreverCreature = "all",
    lockedSlots = {},
    blacklistKinds = {},
    optConstraints = { minHit = 0, minDef = 0, minFireRes = 0, minNatureRes = 0, minFrostRes = 0, minShadowRes = 0, artisanLimit = 1 },
    dockSidePanel = true,
})

function Forever.IsSkyborne()
    if type(UnitRace) == "function" then
        local ok, _, token, raceID = pcall(UnitRace, "player")
        if ok then
            if Forever.SKYBORNE_RACE_IDS[tonumber(raceID) or 0] then return true end
            if type(token) == "string" and token:lower():find("skyborne", 1, true) then return true end
        end
    end
    return false
end

function Forever.IsNightTime()
    if type(GetGameTime) == "function" then
        local ok, hour = pcall(GetGameTime)
        hour = ok and tonumber(hour) or 12
        return hour < 6 or hour >= 20
    end
    return false
end

function Forever.ReadActiveTraitRanks()
    local ranks = {}
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then
        return ranks
    end
    local okId, cfgId = pcall(C_ClassTalents.GetActiveConfigID)
    if not (okId and type(cfgId) == "number" and cfgId > 0) then return ranks end
    local okCfg, cfg = pcall(C_Traits.GetConfigInfo, cfgId)
    if not (okCfg and type(cfg) == "table" and type(cfg.treeIDs) == "table") then return ranks end
    for _, treeID in ipairs(cfg.treeIDs) do
        local okN, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        if okN and type(nodes) == "table" then
            for _, nodeID in ipairs(nodes) do
                local okI, info = pcall(C_Traits.GetNodeInfo, cfgId, nodeID)
                if okI and type(info) == "table" and (tonumber(info.activeRank) or 0) > 0 then
                    ranks[nodeID] = info.activeRank
                end
            end
        end
    end
    return ranks
end

function Forever.ConditionalBonus(item, ctx)
    if type(item) ~= "table" then return 0 end
    ctx = ctx or {}
    local bonus = 0
    if item.biome and ctx.biome and ctx.biome ~= "auto" and item.biome == ctx.biome then
        bonus = bonus + (tonumber(item.biomeBonus) or 0)
    end
    if item.timeOfDay and ((item.timeOfDay == "night" and ctx.night) or (item.timeOfDay == "day" and not ctx.night)) then
        bonus = bonus + (tonumber(item.timeBonus) or 0)
    end
    if item.vsCreature and ctx.creature and ctx.creature ~= "all" and item.vsCreature == ctx.creature then
        bonus = bonus + (tonumber(item.creatureBonus) or 0)
    end
    if item.skyborneBonus and ctx.skyborne then
        bonus = bonus + (tonumber(item.skyborneBonus) or 0)
    end
    return bonus
end

function Forever.IsSlotLocked(slotKey)
    local t = ns.db and ns.db.lockedSlots
    return type(t) == "table" and t[slotKey] == true
end

function Forever.SetSlotLocked(slotKey, locked)
    if not ns.db then return end
    ns.db.lockedSlots = type(ns.db.lockedSlots) == "table" and ns.db.lockedSlots or {}
    ns.db.lockedSlots[slotKey] = locked and true or nil
end

function Forever.IsBlacklistedKind(kind)
    local t = ns.db and ns.db.blacklistKinds
    return type(t) == "table" and t[kind] == true
end

function Forever.SetBlacklistKind(kind, blocked)
    if not ns.db then return end
    ns.db.blacklistKinds = type(ns.db.blacklistKinds) == "table" and ns.db.blacklistKinds or {}
    ns.db.blacklistKinds[kind] = blocked and true or nil
end

function Forever.OptimizeSet(candidatesBySlot, constraints)
    constraints = constraints or (ns.db and ns.db.optConstraints) or {}
    local minHit = tonumber(constraints.minHit) or 0
    local minDef = tonumber(constraints.minDef) or 0
    local minFire = tonumber(constraints.minFireRes) or 0
    local minNature = tonumber(constraints.minNatureRes) or 0
    local minFrost = tonumber(constraints.minFrostRes) or 0
    local minShadow = tonumber(constraints.minShadowRes) or 0
    local artisanCap = tonumber(constraints.artisanLimit) or 1
    local forcedSetID = tonumber(constraints.forcedSetID)
    local forcedSetCount = tonumber(constraints.forcedSetCount) or 0

    local slots = {}
    for slotKey, list in pairs(candidatesBySlot or {}) do
        if type(list) == "table" and #list > 0 then
            local trimmed = {}
            for i = 1, min(#list, 5) do
                local cand = list[i]
                if not (cand.sourceKind and Forever.IsBlacklistedKind(cand.sourceKind)) then
                    trimmed[#trimmed + 1] = cand
                end
            end
            if #trimmed > 0 then
                sort(trimmed, function(a, b) return (a.score or 0) > (b.score or 0) end)
                slots[#slots + 1] = { key = slotKey, list = trimmed }
            end
        end
    end
    sort(slots, function(a, b) return tostring(a.key) < tostring(b.key) end)
    local nSlots = #slots
    if nSlots == 0 then return { items = {}, score = 0, satisfied = true } end

    local suffixMax = {}
    suffixMax[nSlots + 1] = 0
    for i = nSlots, 1, -1 do
        suffixMax[i] = suffixMax[i + 1] + (slots[i].list[1].score or 0)
    end

    local bestScore, bestChoice, bestTotals, bestSatisfied = -1e12, nil, nil, false
    local cur = {}
    local visited = 0
    local MAX_NODES = 6000

    local function dfs(idx, score, hit, def, fr, nr, fzr, sr, artisan1, artisan2, setCnt)
        visited = visited + 1
        if visited > MAX_NODES then return end
        if bestSatisfied and (score + suffixMax[idx]) <= bestScore then return end
        if idx > nSlots then
            local ok = (hit >= minHit) and (def >= minDef)
                and (fr >= minFire) and (nr >= minNature) and (fzr >= minFrost) and (sr >= minShadow)
                and (not forcedSetID or setCnt >= forcedSetCount)
            if (ok and (not bestSatisfied or score > bestScore))
                or (not bestSatisfied and not ok and score > bestScore) then
                bestSatisfied = ok
                bestScore = score
                bestChoice = {}
                for k, v in pairs(cur) do bestChoice[k] = v end
                bestTotals = { hit = hit, def = def, fireRes = fr, natureRes = nr, frostRes = fzr, shadowRes = sr, setCount = setCnt }
            end
            return
        end
        local slot = slots[idx]
        for i = 1, #slot.list do
            local item = slot.list[i]
            local a1 = artisan1 + (item.artisanTier == 1 and 1 or 0)
            local a2 = artisan2 + (item.artisanTier == 2 and 1 or 0)
            if a1 <= artisanCap and a2 <= artisanCap then
                local st = item.stats or {}
                cur[slot.key] = item
                dfs(idx + 1,
                    score + (item.score or 0),
                    hit + (st.hit or 0),
                    def + (st.def or st.defSkill or 0),
                    fr + (st.fireRes or 0),
                    nr + (st.natureRes or 0),
                    fzr + (st.frostRes or 0),
                    sr + (st.shadowRes or 0),
                    a1, a2,
                    setCnt + ((forcedSetID and item.setID == forcedSetID) and 1 or 0))
            end
        end
        cur[slot.key] = nil
    end

    dfs(1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    return {
        items = bestChoice or {},
        score = bestScore > -1e11 and bestScore or 0,
        totals = bestTotals or {},
        satisfied = bestSatisfied,
    }
end

local function jsonEscape(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("[\1-\31]", "")
end

function Forever.ExportWowSimsJSON()
    local _, classFile = UnitClass and UnitClass("player") or nil, "WARRIOR"
    local _, raceFile = UnitRace and UnitRace("player") or nil, "Human"
    local level = (UnitLevel and UnitLevel("player")) or 60
    local items = {}
    for slot = 1, 18 do
        if slot ~= 4 then
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slot) or nil
            local id, ench, suffix = 0, 0, 0
            if type(link) == "string" then
                local a, b, _, _, _, _, _, c = link:match("item:(%d+):(%d*):(%d*):(%d*):(%d*):(%d*):([%-]?%d*):?(%d*)")
                id = tonumber(a) or 0
                ench = tonumber(b) or 0
                suffix = tonumber(c) or 0
            end
            if id > 0 then
                items[#items + 1] = format('{"slot":%d,"id":%d,"enchant":%d,"randomSuffix":%d}', slot, id, ench, suffix)
            end
        end
    end
    return format('{"class":"%s","race":"%s","level":%d,"gear":{"items":[%s]}}',
        jsonEscape(classFile), jsonEscape(raceFile), tonumber(level) or 60, concat(items, ","))
end

function Forever.SearchAuctionHouse(itemName)
    itemName = Core.Str(itemName)
    if not itemName or itemName == "" then return false end
    if C_AuctionHouse and type(C_AuctionHouse.SendBrowseQuery) == "function"
        and _G.AuctionHouseFrame and _G.AuctionHouseFrame.IsShown and _G.AuctionHouseFrame:IsShown() then
        local ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = itemName, sorts = {}, filters = {} })
        return ok
    end
    if _G.BrowseName and _G.AuctionFrameBrowse_Search and _G.AuctionFrame and _G.AuctionFrame:IsShown() then
        pcall(_G.BrowseName.SetText, _G.BrowseName, itemName)
        pcall(_G.AuctionFrameBrowse_Search)
        return true
    end
    return false
end

function Forever.CurrentInstanceName()
    if type(GetInstanceInfo) ~= "function" then return nil end
    local ok, name, instType = pcall(GetInstanceInfo)
    if ok and type(name) == "string" and name ~= "" and (instType == "party" or instType == "raid") then
        return name
    end
    return nil
end

function Forever.SortedWishlist(currentInst)
    local db = ns.db and ns.db.reviewWishes
    if type(db) ~= "table" then return {} end
    currentInst = currentInst or Forever.CurrentInstanceName()
    local lowerInst = currentInst and currentInst:lower() or nil
    local out = {}
    for id, on in pairs(db) do
        local numID = tonumber(id)
        if numID and on then
            local src = ns.Sources and ns.Sources.Of and ns.Sources.Of(numID) or {}
            local here = false
            local srcText = ""
            if type(src) == "table" and src[1] then
                srcText = tostring(src[1].place or src[1].zone or src[1].boss or "")
                if lowerInst then
                    for _, row in ipairs(src) do
                        local p = tostring(row.place or row.zone or ""):lower()
                        if p ~= "" and p:find(lowerInst, 1, true) then here = true break end
                    end
                end
            end
            local name = (_G.BayzUICatalogV1 and _G.BayzUICatalogV1.name and _G.BayzUICatalogV1.name(numID))
                or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(numID))
                or ("#" .. numID)
            out[#out + 1] = { id = numID, name = tostring(name), inCurrentDungeon = here, source = srcText }
        end
    end
    sort(out, function(a, b)
        if a.inCurrentDungeon ~= b.inCurrentDungeon then return a.inCurrentDungeon end
        return a.name < b.name
    end)
    return out
end

local toastedWish = {}
function Forever.OnLootChat(msg)
    msg = Core.Str(msg)
    if not msg or not ns.IsReviewWish then return false end
    for idStr in msg:gmatch("item:(%d+)") do
        local id = tonumber(idStr)
        if id and ns.IsReviewWish(id) and not toastedWish[id] then
            toastedWish[id] = true
            local name = (_G.BayzUICatalogV1 and _G.BayzUICatalogV1.name and _G.BayzUICatalogV1.name(id)) or ("#" .. id)
            local text = ns.T(
                format("|cffff8000[위시리스트 획득!]|r %s", name),
                format("|cffff8000[Wishlist Drop!]|r %s", name))
            if _G.UIErrorsFrame and type(_G.UIErrorsFrame.AddMessage) == "function" then
                pcall(_G.UIErrorsFrame.AddMessage, _G.UIErrorsFrame, text, 1, 0.55, 0.12)
            end
            if _G.DEFAULT_CHAT_FRAME then _G.DEFAULT_CHAT_FRAME:AddMessage(text) end
            if type(PlaySound) == "function" then pcall(PlaySound, 888) end
            return true
        end
    end
    return false
end

function Forever.InspectMouseover()
    if Core.InCombat() then return false end
    if type(UnitExists) == "function" and UnitExists("mouseover") and type(CanInspect) == "function" and CanInspect("mouseover") then
        if type(InspectUnit) == "function" then
            pcall(InspectUnit, "mouseover")
            return true
        elseif type(NotifyInspect) == "function" then
            pcall(NotifyInspect, "mouseover")
            return true
        end
    end
    return false
end

local dockPanel
local function ensureDockPanel()
    if dockPanel then return dockPanel end
    local f = CreateFrame("Frame", "BayzUIBestGearDock", UIParent)
    f:SetSize(196, 206)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.08, 0.13, 0.94)
    local bar = f:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(2)
    bar:SetColorTexture(1.0, 0.83, 0.37, 0.95)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -10)
    f.title:SetTextColor(1.0, 0.83, 0.37)
    f.title:SetText("BayzUI - BiS")

    f.summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.summary:SetPoint("TOPLEFT", 10, -30)
    f.summary:SetWidth(176)
    f.summary:SetJustifyH("LEFT")

    local function makeBtn(y, labelText, onClick)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(176, 22)
        b:SetPoint("TOPLEFT", 10, y)
        b:SetText(labelText)
        b:SetScript("OnClick", onClick)
        return b
    end
    f.btnOpen = makeBtn(-78, ns.T("추천 장비 창 (/bzgear)", "Open Gear Finder"), function()
        if ns.Window and ns.Window.Toggle then ns.Window.Toggle() end
    end)
    f.btnEquip = makeBtn(-104, ns.T("가방 최적 장비 착용", "Auto-Equip Best"), function()
        if ns.Recommend and ns.Recommend.EquipBest then ns.Recommend.EquipBest() end
    end)
    f.btnWish = makeBtn(-130, ns.T("위시리스트 보기", "Wish List"), function()
        Forever.OpenWishlistModal()
    end)
    f.btnSim = makeBtn(-156, ns.T("WowSims JSON 복사", "WowSims JSON"), function()
        Forever.OpenSimExportModal()
    end)
    f.btnHide = makeBtn(-180, ns.T("도킹 패널 숨기기", "Hide Dock"), function()
        if ns.db then ns.db.dockSidePanel = false end
        f:Hide()
    end)
    f:Hide()
    dockPanel = f
    return f
end

function Forever.AnchorDockTo(host)
    if not (ns.db and ns.db.dockSidePanel ~= false) or Core.InCombat() then return end
    if not (host and host.IsShown and host:IsShown()) then return end
    local f = ensureDockPanel()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, -12)
    local cnt = 0
    if ns.Recommend and ns.Recommend.PreviewBagUpgrades then
        local ok, n = pcall(ns.Recommend.PreviewBagUpgrades)
        if ok and type(n) == "number" then cnt = n end
    end
    local wishes = Forever.SortedWishlist()
    local hereCnt = 0
    for i = 1, #wishes do if wishes[i].inCurrentDungeon then hereCnt = hereCnt + 1 end end
    f.summary:SetText(ns.T(
        format("가방 업그레이드: %d개\n위시리스트: %d개 (현재 던전 %d)", cnt, #wishes, hereCnt),
        format("Bag upgrades: %d\nWishlist: %d (%d here)", cnt, #wishes, hereCnt)))
    f:Show()
end

local wishModal, simModal
function Forever.OpenWishlistModal()
    if not wishModal then
        local f = CreateFrame("Frame", "BayzUIBestGearWishlist", UIParent)
        f:SetSize(440, 360)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.08, 0.13, 0.96)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.title:SetTextColor(1, 0.83, 0.37)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        f.rows = {}
        for i = 1, 11 do
            local r = CreateFrame("Button", nil, f)
            r:SetPoint("TOPLEFT", 12, -44 - (i - 1) * 26)
            r:SetPoint("TOPRIGHT", -12, -44 - (i - 1) * 26)
            r:SetHeight(24)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.label:SetPoint("LEFT", 4, 0)
            r.label:SetPoint("RIGHT", -56, 0)
            r.label:SetJustifyH("LEFT")
            r.del = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
            r.del:SetSize(48, 20)
            r.del:SetPoint("RIGHT", -2, 0)
            r.del:SetText("X")
            r.del:SetScript("OnClick", function(self)
                if self._id and ns.Compare and ns.Compare.SetWish then
                    ns.Compare.SetWish(self._id, false)
                    Forever.OpenWishlistModal()
                end
            end)
            r:SetScript("OnClick", function(self, btn)
                if btn == "RightButton" and self._name then Forever.SearchAuctionHouse(self._name) end
            end)
            f.rows[i] = r
        end
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "BayzUIBestGearWishlist" end
        wishModal = f
    end
    local list = Forever.SortedWishlist()
    wishModal.title:SetText(ns.T(format("위시리스트 (%d)", #list), format("Wish List (%d)", #list)))
    for i = 1, #wishModal.rows do
        local row = wishModal.rows[i]
        local item = list[i]
        if item then
            local prefix = item.inCurrentDungeon and "|cffff8000[현재 던전]|r " or ""
            row.label:SetText(prefix .. item.name .. (item.source ~= "" and ("  |cff9fb0c2" .. item.source .. "|r") or ""))
            row._name = item.name
            row.del._id = item.id
            row:Show()
        else
            row:Hide()
        end
    end
    wishModal:Show()
    return wishModal
end

function Forever.OpenSimExportModal()
    if not simModal then
        local f = CreateFrame("Frame", "BayzUIBestGearSimExport", UIParent)
        f:SetSize(500, 260)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.08, 0.13, 0.96)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.title:SetTextColor(1, 0.83, 0.37)
        f.title:SetText("WowSims JSON Export (Ctrl+C)")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb:SetMultiLine(true)
        eb:SetPoint("TOPLEFT", 16, -44)
        eb:SetPoint("BOTTOMRIGHT", -16, 16)
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        f.eb = eb
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "BayzUIBestGearSimExport" end
        simModal = f
    end
    local json = Forever.ExportWowSimsJSON()
    simModal.eb:SetText(json)
    simModal.eb:HighlightText()
    simModal:Show()
    simModal.eb:SetFocus()
    return simModal
end

local hookedDock = {}
local function hookHost(frame)
    if not frame or hookedDock[frame] or not frame.HookScript then return end
    hookedDock[frame] = true
    pcall(frame.HookScript, frame, "OnShow", function(self) Forever.AnchorDockTo(self) end)
    pcall(frame.HookScript, frame, "OnHide", function()
        if dockPanel and not ((CharacterFrame and CharacterFrame:IsShown()) or (InspectFrame and InspectFrame:IsShown())) then
            dockPanel:Hide()
        end
    end)
end

Core.On("ACTIVE_TALENT_GROUP_CHANGED", function()
    if ns.Score and ns.Score.Refresh then ns.Score.Refresh() end
    Core.Tell("spec")
end)
Core.On("CHAT_MSG_LOOT", function(msg) Forever.OnLootChat(msg) end)
Core.On("PLAYER_LOGIN", function()
    hookHost(rawget(_G, "CharacterFrame"))
    hookHost(rawget(_G, "InspectFrame"))
end)
Core.On("ADDON_LOADED", function(name)
    if name == "Blizzard_InspectUI" then hookHost(rawget(_G, "InspectFrame")) end
end)
