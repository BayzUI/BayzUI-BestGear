local ADDON, ns = ...

local type, pairs, ipairs, tonumber, tostring, pcall, rawget, setmetatable =
    type, pairs, ipairs, tonumber, tostring, pcall, rawget, setmetatable
local floor, min, max, format, concat, sort, remove, insert =
    math.floor, math.min, math.max, string.format, table.concat, table.sort, table.remove, table.insert

local Core = ns.Core
local Badge = {}
ns.LootRollBadge = Badge

Core.Defaults({ lootRollBadge = true, lootRollHistory = true })

local MAX_ROLL_FRAMES = 4
local MAX_HISTORY = 40
local HISTORY_WIN_NAME = "BayzUIBestGearRollLog"
local HISTORY_ROW_H = 26
local COLOR = {
    upgrade   = { 0.30, 0.92, 0.50 },
    wish      = { 1.00, 0.82, 0.25 },
    same      = { 0.56, 0.80, 0.98 },
    downgrade = { 0.72, 0.74, 0.78 },
    unusable  = { 0.88, 0.44, 0.44 },
}
local CHOICE_COLOR = {
    need  = { 0.35, 0.92, 0.52 },
    greed = { 0.96, 0.80, 0.32 },
    de    = { 0.72, 0.56, 0.98 },
    pass  = { 0.58, 0.62, 0.68 },
}

local badges = setmetatable({}, { __mode = "k" })
local hookedFrames = setmetatable({}, { __mode = "k" })
local wired = false
local rollHistory = {}
local historyByRollID = {}
local historySeq = 0
local historyWindow = nil
local globalPatterns = nil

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

local function choiceKey(rollType)
    if rollType == 1 or rollType == "need" then return "need" end
    if rollType == 2 or rollType == "greed" then return "greed" end
    if rollType == 3 or rollType == "de" then return "de" end
    if rollType == 0 or rollType == "pass" then return "pass" end
    return nil
end

local function choiceLabel(key)
    if key == "need" then return ns.T("입찰", "Need") end
    if key == "greed" then return ns.T("차비", "Greed") end
    if key == "de" then return ns.T("마추", "DE") end
    if key == "pass" then return ns.T("포기", "Pass") end
    return "-"
end

local function nowClock()
    if type(date) == "function" then
        local ok, s = pcall(date, "%H:%M")
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return "--:--"
end

local function playerSelfName()
    if ns.player and Core.Str(ns.player.name) then return ns.player.name end
    if type(UnitName) == "function" then
        local ok, n = pcall(UnitName, "player")
        n = ok and Core.Str(n) or nil
        if n then return n end
    end
    return ns.T("나", "You")
end

local function itemNameFromLink(link)
    local s = Core.Str(link)
    if not s then return nil end
    return s:match("%[(.-)%]")
end

local function historyEnabled()
    return not ns.db or ns.db.lootRollHistory ~= false
end

local function refreshHistoryUI()
    if historyWindow and historyWindow.open then
        historyWindow:Refresh()
    end
end

local function findEntryForItem(itemID, link, preferOpen)
    for i = 1, #rollHistory do
        local e = rollHistory[i]
        local sameItem = (itemID and e.itemID == itemID) or (link and e.link == link)
        if sameItem and (not preferOpen or (not e.winner and not e.allPassed)) then
            return e
        end
    end
    return nil
end

local function addHistoryEntry(rollID, link, texture, name, quality)
    if not historyEnabled() then return nil end
    local itemID = safeItemID(link)
    local entry = rollID and historyByRollID[rollID] or nil
    if not entry and itemID then
        local existing = findEntryForItem(itemID, link, true)
        if existing and not existing.rollID and rollID then
            entry = existing
            entry.rollID = rollID
            historyByRollID[rollID] = entry
        end
    end
    if not entry then
        historySeq = historySeq + 1
        entry = {
            seq = historySeq,
            rollID = rollID,
            itemID = itemID,
            link = link,
            name = Core.Str(name) or itemNameFromLink(link) or (itemID and ("#" .. itemID) or "?"),
            icon = texture or 134400,
            quality = Core.Num(quality) or 1,
            time = (type(time) == "function" and Core.Num(time())) or historySeq,
            timeText = nowClock(),
            rolls = {},
        }
        insert(rollHistory, 1, entry)
        if rollID then historyByRollID[rollID] = entry end
        while #rollHistory > MAX_HISTORY do
            local dropped = remove(rollHistory)
            if dropped and dropped.rollID and historyByRollID[dropped.rollID] == dropped then
                historyByRollID[dropped.rollID] = nil
            end
        end
    else
        if link and not entry.link then entry.link = link end
        if itemID and not entry.itemID then entry.itemID = itemID end
        if Core.Str(name) then entry.name = name end
        if texture and (not entry.icon or entry.icon == 134400) then entry.icon = texture end
        if Core.Num(quality) then entry.quality = quality end
    end
    if entry.link then
        local info = Badge.Evaluate(entry.link)
        if info then
            entry.evalText = info.text
            entry.evalKind = info.kind
        end
        if (not entry.icon or entry.icon == 134400) and C_Item and type(C_Item.GetItemIconByID) == "function" and entry.itemID then
            local okI, ic = pcall(C_Item.GetItemIconByID, entry.itemID)
            if okI and ic then entry.icon = ic end
        end
        local getItemInfo = (C_Item and type(C_Item.GetItemInfo) == "function" and C_Item.GetItemInfo)
            or rawget(_G, "GetItemInfo")
        if entry.quality == 1 and type(getItemInfo) == "function" then
            local okQ, nm, _, q, _, _, _, _, _, _, ic = pcall(getItemInfo, entry.link)
            if okQ then
                if Core.Str(nm) then entry.name = nm end
                if Core.Num(q) then entry.quality = q end
                if ic then entry.icon = ic end
            end
        end
    end
    Core.Tell("loot-history")
    refreshHistoryUI()
    return entry
end

function Badge.RecordStart(rollID, link, texture, name, quality)
    rollID = Core.Num(rollID)
    if not historyEnabled() then return nil end
    if rollID and not link then
        local getLink = rawget(_G, "GetLootRollItemLink")
        if type(getLink) == "function" then
            local okL, l = pcall(getLink, rollID)
            if okL then link = Core.Str(l) end
        end
    end
    if rollID and (not name or not texture or not quality) then
        local getInfo = rawget(_G, "GetLootRollItemInfo")
        if type(getInfo) == "function" then
            local okI, tex, nm, _, q = pcall(getInfo, rollID)
            if okI then
                texture = texture or tex
                name = name or Core.Str(nm)
                quality = quality or Core.Num(q)
            end
        end
    end
    if not link and not name then return nil end
    return addHistoryEntry(rollID, link, texture, name, quality)
end

function Badge.RecordChoice(rollID, rollType)
    if not historyEnabled() then return false end
    rollID = Core.Num(rollID)
    local key = choiceKey(rollType)
    if not (rollID and key) then return false end
    local entry = historyByRollID[rollID] or Badge.RecordStart(rollID)
    if not entry then return false end
    entry.myChoice = key
    Core.Tell("loot-history")
    refreshHistoryUI()
    return true
end

local function compileGlobalPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil, nil end
    local order = {}
    local idx = 0
    local pat = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", function(c) return "%" .. c end)
    pat = pat:gsub("%%%%(%d+)%$([sd])", function(n, spec)
        order[#order + 1] = tonumber(n)
        return spec == "d" and "(%d+)" or "(.+)"
    end)
    pat = pat:gsub("%%%%([sd])", function(spec)
        idx = idx + 1
        order[#order + 1] = idx
        return spec == "d" and "(%d+)" or "(.+)"
    end)
    return "^" .. pat .. "$", order
end

local function matchGlobal(msg, globalName)
    if not globalPatterns then globalPatterns = {} end
    local spec = globalPatterns[globalName]
    if spec == nil then
        local raw = rawget(_G, globalName)
        if type(raw) == "string" and raw ~= "" then
            local pat, order = compileGlobalPattern(raw)
            spec = { pat = pat, order = order }
        else
            spec = false
        end
        globalPatterns[globalName] = spec
    end
    if not spec then return nil end
    local caps = { msg:match(spec.pat) }
    if not caps[1] then return nil end
    local out = {}
    for i = 1, #caps do
        local pos = spec.order[i] or i
        out[pos] = caps[i]
    end
    return out
end

local function appendRoll(entry, player, rollVal, choice)
    if not (entry and player and player ~= "") then return end
    for i = 1, #entry.rolls do
        local r = entry.rolls[i]
        if r.player == player then
            if rollVal then r.roll = rollVal end
            if choice then r.choice = choice end
            return
        end
    end
    entry.rolls[#entry.rolls + 1] = { player = player, roll = rollVal, choice = choice }
end

local function parseRollChat(msg)
    -- 1) Won (with roll or without roll)
    local c = matchGlobal(msg, "LOOT_ROLL_YOU_WON")
    if c and c[1] then return "win", playerSelfName(), c[1], nil end
    c = matchGlobal(msg, "LOOT_ROLL_WON")
    if c and c[1] and c[2] then return "win", c[1], c[2], nil end

    -- 2) All passed
    c = matchGlobal(msg, "LOOT_ROLL_ALL_PASSED")
    if c and c[1] then return "allpass", nil, c[1], nil end

    -- 3) Individual rolls (Need / Greed / Disenchant)
    for _, def in ipairs({
        { "LOOT_ROLL_ROLLED_NEED", "need" },
        { "LOOT_ROLL_ROLLED_GREED", "greed" },
        { "LOOT_ROLL_ROLLED_DE", "de" },
    }) do
        c = matchGlobal(msg, def[1])
        if c and c[1] and c[2] and c[3] then
            return "roll", c[3], c[2], tonumber(c[1]), def[2]
        end
    end

    -- 4) Passed
    c = matchGlobal(msg, "LOOT_ROLL_YOU_PASSED")
    if c and c[1] then return "pass", playerSelfName(), c[1], nil, "pass" end
    c = matchGlobal(msg, "LOOT_ROLL_PASSED")
    if c and c[1] and c[2] then return "pass", c[1], c[2], nil, "pass" end

    -- 5) Portable fallback for koKR / enUS messages (incl. unit tests)
    local link = msg:match("(|c%x+|Hitem:[^|]+|h%[.-%]|h|r)") or msg:match("(|Hitem:[^|]+|h%[.-%]|h)")
    if not link then return nil end
    local who, rollNum
    if msg:find("모두 포기", 1, true) or msg:find("Everyone passed", 1, true) then
        return "allpass", nil, link, nil
    end
    who = msg:match("^(.+)님이 .- 획득했습니다") or msg:match("^(.+) won:")
    if who then
        if who == "당신" or who == "You" then who = playerSelfName() end
        return "win", who, link, nil
    end
    if msg:find("획득했습니다", 1, true) or msg:find("^You won:") then
        return "win", playerSelfName(), link, nil
    end
    rollNum, who = msg:match("입찰 주사위: (%d+) %- (.+)$")
    if rollNum and who then return "roll", who, link, tonumber(rollNum), "need" end
    rollNum, who = msg:match("차비 주사위: (%d+) %- (.+)$")
    if rollNum and who then return "roll", who, link, tonumber(rollNum), "greed" end
    rollNum, who = msg:match("마력 추출 주사위: (%d+) %- (.+)$")
    if rollNum and who then return "roll", who, link, tonumber(rollNum), "de" end
    rollNum, who = msg:match("Need Roll %- (%d+) for .- by (.+)$")
    if rollNum and who then return "roll", who, link, tonumber(rollNum), "need" end
    rollNum, who = msg:match("Greed Roll %- (%d+) for .- by (.+)$")
    if rollNum and who then return "roll", who, link, tonumber(rollNum), "greed" end
    rollNum, who = msg:match("Disenchant Roll %- (%d+) for .- by (.+)$")
    if rollNum and who then return "roll", who, link, tonumber(rollNum), "de" end
    who = msg:match("^(.+)님이 .- 포기했습니다") or msg:match("^(.+) passed on:")
    if who then
        if who == "당신" or who == "You" then who = playerSelfName() end
        return "pass", who, link, nil, "pass"
    end
    return nil
end

function Badge.RecordChat(msg)
    if not historyEnabled() then return false end
    msg = Core.Str(msg)
    if not msg then return false end
    local kind, who, link, rollVal, choice = parseRollChat(msg)
    if not kind or not link then return false end
    local itemID = safeItemID(link)
    local entry = findEntryForItem(itemID, link, true) or findEntryForItem(itemID, link, false)
    if not entry then
        entry = addHistoryEntry(nil, link, nil, itemNameFromLink(link), nil)
    end
    if not entry then return false end
    local me = playerSelfName()
    if kind == "roll" then
        appendRoll(entry, who, rollVal, choice)
        if who == me and choice then entry.myChoice = choice end
    elseif kind == "pass" then
        appendRoll(entry, who, nil, "pass")
        if who == me and not entry.myChoice then entry.myChoice = "pass" end
    elseif kind == "allpass" then
        entry.allPassed = true
    elseif kind == "win" then
        entry.winner = who
        for i = 1, #entry.rolls do
            if entry.rolls[i].player == who then
                entry.winRoll = entry.rolls[i].roll
                entry.winType = entry.rolls[i].choice
                break
            end
        end
    end
    Core.Tell("loot-history")
    refreshHistoryUI()
    return true
end

function Badge.History()
    return rollHistory
end

function Badge.ClearHistory()
    rollHistory = {}
    historyByRollID = {}
    Core.Tell("loot-history")
    refreshHistoryUI()
end

local function formatOutcome(entry)
    if entry.winner then
        local suffix = ""
        if entry.winRoll then
            suffix = format(" (%d)", entry.winRoll)
        end
        return ns.F("획득: %s%s", "Won: %s%s", entry.winner, suffix), 0.45, 0.92, 0.58
    end
    if entry.allPassed then
        return ns.T("전원 포기", "All passed"), 0.58, 0.62, 0.68
    end
    if #entry.rolls > 0 then
        return ns.F("굴림 %d명", "%d rolled", #entry.rolls), 0.72, 0.84, 0.98
    end
    return ns.T("진행 중", "Rolling"), 0.95, 0.82, 0.40
end

local function describeHistoryWindow()
    if historyWindow then return historyWindow end
    local W = ns.Widgets
    if not (W and type(W.Window) == "function") then return nil end
    historyWindow = W.Window({
        name = HISTORY_WIN_NAME,
        title = { "주사위 입찰 기록", "Loot Roll History" },
        width = 560, height = 380,
        posKey = "rollLogPoint",
        alphaKey = "mainAlpha",
        resize = { key = "rollLogSize", minW = 480, maxW = 860, minH = 260, maxH = 680 },
        topics = { "loot-history", "language" },
        build = function(win, _, body)
            win.summary = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            win.summary:SetPoint("TOPLEFT", body, "TOPLEFT", 2, -2)
            win.summary:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2)
            win.summary:SetJustifyH("LEFT")

            local panel = W.Panel(body)
            panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -20)
            panel:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 32)
            win.panel = panel

            win.list = W.List(panel, {
                rowHeight = HISTORY_ROW_H, window = win, select = false,
                key = function(item) return item.seq end,
                empty = { "이번 접속에서 기록된 주사위 입찰 내역이 없습니다.\n던전·공격대에서 주사위가 뜨면 자동으로 기록됩니다.",
                    "No loot rolls recorded this session.\nDungeon and raid rolls are logged automatically." },
                create = function(parent)
                    local row = CreateFrame("Button", nil, parent)
                    row:RegisterForClicks("LeftButtonUp")
                    row.time = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                    row.time:SetPoint("LEFT", row, "LEFT", 4, 0)
                    row.time:SetWidth(36)
                    row.time:SetJustifyH("LEFT")

                    row.icon = row:CreateTexture(nil, "ARTWORK")
                    row.icon:SetSize(20, 20)
                    row.icon:SetPoint("LEFT", row.time, "RIGHT", 2, 0)
                    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

                    row.result = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.result:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                    row.result:SetWidth(148)
                    row.result:SetJustifyH("RIGHT")
                    if row.result.SetWordWrap then row.result:SetWordWrap(false) end

                    row.choice = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.choice:SetPoint("RIGHT", row.result, "LEFT", -8, 0)
                    row.choice:SetWidth(46)
                    row.choice:SetJustifyH("CENTER")

                    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
                    row.name:SetPoint("RIGHT", row.choice, "LEFT", -6, 0)
                    row.name:SetJustifyH("LEFT")
                    if row.name.SetWordWrap then row.name:SetWordWrap(false) end
                    return row
                end,
                draw = function(row, item)
                    row.time:SetText(item.timeText or "--:--")
                    row.icon:SetTexture(item.icon or 134400)
                    local r, g, b = W.QualityColor(item.quality or 1)
                    row.name:SetText(item.name or "?")
                    row.name:SetTextColor(r, g, b)

                    local ck = item.myChoice
                    local cc = ck and CHOICE_COLOR[ck] or nil
                    row.choice:SetText(choiceLabel(ck))
                    if cc then
                        row.choice:SetTextColor(cc[1], cc[2], cc[3])
                    else
                        row.choice:SetTextColor(0.55, 0.58, 0.64)
                    end

                    local outText, or_, og, ob = formatOutcome(item)
                    row.result:SetText(outText)
                    row.result:SetTextColor(or_, og, ob)
                end,
                onClick = function(_, item)
                    if item and item.link and IsShiftKeyDown and IsShiftKeyDown() and type(ChatEdit_InsertLink) == "function" then
                        pcall(ChatEdit_InsertLink, item.link)
                    end
                end,
                onEnter = function(row, item)
                    if not (GameTooltip and item) then return end
                    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                    local shown = false
                    if item.link and type(GameTooltip.SetHyperlink) == "function" then
                        shown = pcall(GameTooltip.SetHyperlink, GameTooltip, item.link)
                    elseif item.itemID and type(GameTooltip.SetItemByID) == "function" then
                        shown = pcall(GameTooltip.SetItemByID, GameTooltip, item.itemID)
                    end
                    if not shown then
                        local r, g, b = W.QualityColor(item.quality or 1)
                        GameTooltip:SetText(item.name or "?", r, g, b)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(ns.T("주사위 입찰 내역", "Loot Roll Details"), 1.0, 0.82, 0.25)
                    if item.evalText then
                        local ec = COLOR[item.evalKind] or COLOR.downgrade
                        GameTooltip:AddDoubleLine(ns.T("내 평가", "My Eval"), item.evalText, 0.72, 0.78, 0.85, ec[1], ec[2], ec[3])
                    end
                    if item.myChoice then
                        local cc = CHOICE_COLOR[item.myChoice] or COLOR.downgrade
                        GameTooltip:AddDoubleLine(ns.T("내 선택", "My Choice"), choiceLabel(item.myChoice), 0.72, 0.78, 0.85, cc[1], cc[2], cc[3])
                    end
                    local outText, or_, og, ob = formatOutcome(item)
                    GameTooltip:AddDoubleLine(ns.T("결과", "Outcome"), outText, 0.72, 0.78, 0.85, or_, og, ob)
                    if #item.rolls > 0 then
                        GameTooltip:AddLine(" ")
                        for i = 1, min(#item.rolls, 12) do
                            local rr = item.rolls[i]
                            local cc = CHOICE_COLOR[rr.choice] or COLOR.downgrade
                            local right = rr.roll and format("%s (%d)", choiceLabel(rr.choice), rr.roll) or choiceLabel(rr.choice)
                            GameTooltip:AddDoubleLine(rr.player, right, 0.92, 0.95, 0.98, cc[1], cc[2], cc[3])
                        end
                    end
                    if item.link then
                        GameTooltip:AddLine(ns.T("Shift+클릭: 채팅창에 아이템 링크", "Shift+click: link item in chat"), 0.55, 0.65, 0.75, true)
                    end
                    GameTooltip:Show()
                end,
            })
            win.list.frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 3, -3)
            win.list.frame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -3, 3)

            win.countText = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            win.countText:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 2, 6)
            win.countText:SetJustifyH("LEFT")

            win.clearBtn = W.Button(body, {
                text = { "기록 지우기", "Clear History" }, width = 104, height = 24, tone = "red",
                onClick = function() Badge.ClearHistory() end,
                tip = { "이번 접속에서 모은 주사위 입찰 기록을 모두 비웁니다.", "Clears all loot roll entries recorded in this session." },
            })
            win.clearBtn:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
        end,
        refresh = function(win)
            win.summary:SetText(ns.T("세션 내 던전·공격대 주사위 입찰 결과 (행에 마우스를 올려 전체 주사위 내역 확인)",
                "Session dungeon & raid loot roll outcomes (hover a row to see all player rolls)"))
            win.list:SetItems(rollHistory)
            win.countText:SetText(ns.F("총 %d건 (최대 %d건 보관)", "%d entries (keeps last %d)", #rollHistory, MAX_HISTORY))
            W.Enable(win.clearBtn, #rollHistory > 0)
        end,
    })
    return historyWindow
end

function Badge.IsHistoryOpen()
    return historyWindow ~= nil and historyWindow:IsOpen()
end

function Badge.OpenHistory()
    local w = describeHistoryWindow()
    return w and w:Open() or nil
end

function Badge.CloseHistory()
    if historyWindow then historyWindow:Close() end
end

function Badge.ToggleHistory()
    if Badge.IsHistoryOpen() then
        Badge.CloseHistory()
        return false
    end
    Badge.OpenHistory()
    return true
end

local function wire()
    if wired then return end
    wired = true
    if type(hooksecurefunc) == "function" then
        if type(rawget(_G, "GroupLootFrame_OnShow")) == "function" then
            pcall(hooksecurefunc, "GroupLootFrame_OnShow", function(self)
                Badge.AttachFrame(self)
                Badge.RefreshFrame(self)
                if self and Core.Num(self.rollID) then
                    Badge.RecordStart(self.rollID)
                end
            end)
        end
        if type(rawget(_G, "RollOnLoot")) == "function" then
            pcall(hooksecurefunc, "RollOnLoot", function(rollID, rollType)
                Badge.RecordChoice(rollID, rollType)
            end)
        end
    end
    Core.On("START_LOOT_ROLL", function(_, rollID)
        if rollID then Badge.RecordStart(rollID) end
        deferredRefresh()
    end)
    Core.On("CANCEL_LOOT_ROLL", deferredRefresh)
    Core.On("CHAT_MSG_LOOT", function(_, msg)
        Badge.RecordChat(msg)
    end)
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
