local ADDON, ns = ...

local type, tostring = type, tostring
local format, next = string.format, next

local Core = ns.Core

local Criteria = {}
ns.Criteria = Criteria

local W

local NAME, MAIN = "BayzUIBestGearCriteria", "BayzUIBestGearFrame"
local WIDTH, HEIGHT = 400, 500
local ROW = 17
local WEIGHTS = 10
local TOPICS = { "spec", "score", "level", "outfit", "class-view", "view" }
local TONES = {
    plain = { 1, 1, 1 }, dim = { 0.62, 0.62, 0.62 }, gold = { 1, 0.827, 0.373 }, warn = { 1, 0.7, 0.3 },
}
local SOURCES = {
    manual = { "직접 고른 특성입니다.", "The spec you chose." },
    tree = { "특성 포인트가 가장 많은 계열입니다.", "The talent tree with the most points." },
    default = { "특성을 읽지 못해 첫 특성을 씁니다.", "Talents not readable: the first spec is used." },
    other = { "내 특성이 아닌 특성을 보고 있습니다.", "Looking at a spec that is not yours." },
}

local window

local function view()
    local main = ns.Window
    if type(main) == "table" and type(main.View) == "function" then return main.View() end
    return ns.player.class, (ns.Score.Active())
end

local function build()
    local lines, n = {}, 0
    local function add(line)
        n = n + 1
        lines[n] = line
    end
    local function note(key, ko, en, tone)
        local words = ns.T(ko, en)
        add({ key = key, left = words, tip = words, tone = tone or "dim" })
    end
    local function head(key, words) add({ key = key, left = words, tone = "gold" }) end

    local Score = ns.Score
    local class, spec = view()
    local player = ns.player
    local own = class == player.class and not ns.viewClass
    local profile = class and Score.Profile(class, spec, player.level) or nil
    if not profile then
        note("none", "아이템 정보를 불러오는 중입니다...", "Loading item info...")
        return lines
    end
    local totals = own and ns.Outfit.Totals(ns.Outfit.Worn()) or nil
    local rows = Score.Explain(profile, totals)

    head("spec", profile.name or "")
    if own then
        local active, source = Score.Active()
        local words = SOURCES[active == spec and source or "other"]
        if words then note("source", words[1], words[2]) end
    else
        note("source", "다른 직업 보기", "Other class preview")
    end
    for i = 1, #rows do
        local row = rows[i]
        if row.kind == "power" then
            add({ key = "power", left = row.text, right = row.label, tone = "plain" })
            if row.assumed then
                if own then
                    note("assumed", "전투력·주문력을 읽지 못해 레벨 평균으로 계산합니다.",
                        "Power not readable: a level average is used.", "warn")
                else
                    note("assumed", "다른 직업 보기: 적중·전투력은 레벨 평균으로 계산합니다.",
                        "Other class preview: hit and power use level averages.", "warn")
                end
            end
        elseif row.kind == "tank" then
            add({ key = "tank", left = row.text, tone = "plain" })
        end
    end

    head("#bis", "BiS")
    add({ key = "bis1", left = ns.T("선정 기준", "Rule"), right = ns.T("부위별 1위", "Rank #1"),
        tip = ns.T("BiS: 현재 요구 레벨·획득처 조건에서 부위별 1위", "BiS: first in each slot for the current level and source filters"), tone = "plain" })
    add({ key = "bis2", left = ns.T("반지 · 장신구", "Rings & Trinkets"), right = ns.T("1·2위 BiS", "Top 2 BiS"),
        tip = ns.T("반지·장신구는 1·2위가 BiS입니다. 그 아래 순위는 대체품입니다.",
            "For rings and trinkets the top two are BiS. The places below are alternatives."), tone = "plain" })

    local caps = 0
    for i = 1, #rows do
        local row = rows[i]
        if row.kind == "cap" then
            if caps == 0 then head("#caps", ns.T("상한", "Caps")) end
            caps = caps + 1
            local k, v = row.text:match("^(.-):%s*(.+)$")
            add({ key = "cap:" .. tostring(row.key), left = k or row.text, right = v,
                tip = ns.T("적중·숙련·방어 숙련은 상한까지만 높게 칩니다.", "Hit, expertise and defense count fully only up to their caps."),
                tone = "plain" })
        end
    end

    head("#worth", ns.T("능력치 1점의 가치", "Worth of one point"))
    local shown = 0
    for i = 1, #rows do
        local row = rows[i]
        if row.kind == "weight" and shown < WEIGHTS then
            shown = shown + 1
            add({ key = "w:" .. tostring(row.key), left = row.label or tostring(row.key), right = format("%.2f", row.value),
                tip = ns.T("가치: 60레벨 기준값을 지금 레벨과 내 전투력·주문력에 맞춘 값",
                    "Worth: level-60 values fitted to your level and your attack / spell power"),
                tone = "plain" })
        elseif row.kind == "dps" then
            add({ key = "d:" .. tostring(row.key), left = row.label or tostring(row.key), right = format("%.2f", row.value),
                tip = ns.T("점수: 아이템 능력치마다 아래 '1점의 가치'를 곱해 더한 값",
                    "Score: each item stat times its worth per point (below), added up"),
                tone = "plain" })
        end
    end

    head("#notes", ns.T("참고", "Notes"))
    add({ key = "n1", left = ns.T("계산 방식", "Model"), right = ns.T("추정 가중치", "Est. weights"),
        tip = ns.T("60레벨 기준값은 추정값이라 실제와 다를 수 있습니다.", "The level-60 values are estimates and may differ in play."),
        tone = "dim" })
    if type(profile.relics) == "table" and next(profile.relics) ~= nil then
        add({ key = "n2", left = ns.T("성물", "Relics"), right = ns.T("역할별 정렬", "By role"),
            tip = ns.T("성물은 주문 효과가 역할에 맞는 순서로 표시합니다.", "Relics are ordered by how their spell effects suit each role."),
            tone = "dim" })
    end
    return lines
end

local function put(row, name, words)
    if row.shown[name] == words then return end
    row.shown[name] = words
    row[name]:SetText(words or "")
end

local function tone(row, name, key)
    if row.tones[name] == key then return end
    row.tones[name] = key
    local c = TONES[key] or TONES.plain
    row[name]:SetTextColor(c[1], c[2], c[3])
end

local function attach(frame)
    local main = W.windows[MAIN]
    local other = main and main:IsOpen() and main.frame or nil
    if not other then return end
    local right, left = other:GetRight(), other:GetLeft()
    local screen = UIParent:GetWidth()
    if not (right and left and screen) then return end
    frame:ClearAllPoints()
    if right + 4 + WIDTH <= screen then
        frame:SetPoint("TOPLEFT", other, "TOPRIGHT", 4, 0)
    elseif left - 4 - WIDTH >= 0 then
        frame:SetPoint("TOPRIGHT", other, "TOPLEFT", -4, 0)
    else
        frame:SetPoint("TOPRIGHT", other, "TOPRIGHT", -8, -(W.HEADER + 8))
    end
end

local function describe()
    if window then return window end
    W = ns.Widgets
    window = W.Window({
        name = NAME, title = { "BiS 기준", "BiS criteria" }, width = WIDTH, height = HEIGHT, strata = "DIALOG",
        topics = TOPICS,
        build = function(win, _, body)
            win.list = W.List(body, {
                rowHeight = ROW, window = win, select = false,
                key = function(line) return line.key end,
                create = function(row)
                    row.shown, row.tones = {}, {}
                    row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.left:SetPoint("LEFT", row, "LEFT", 2, 0)
                    row.left:SetPoint("RIGHT", row, "RIGHT", -86, 0)
                    row.left:SetJustifyH("LEFT")
                    row.left:SetWordWrap(false)
                    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    row.right:SetPoint("RIGHT", row, "RIGHT", -2, 0)
                    row.right:SetWidth(82)
                    row.right:SetJustifyH("RIGHT")
                    row.right:SetWordWrap(false)
                end,
                draw = function(row, line)
                    put(row, "left", line.left or "")
                    tone(row, "left", line.tone or "plain")
                    put(row, "right", line.right or "")
                    local wide = line.right == nil
                    if row.wide ~= wide then
                        row.wide = wide
                        row.left:SetPoint("RIGHT", row, "RIGHT", wide and -2 or -86, 0)
                    end
                end,
                onEnter = function(row, line)
                    if line.tip and (line.tip ~= line.left or row.left:IsTruncated()) then W.Tip(row, nil, line.tip, "ANCHOR_LEFT") end
                end,
            })
            win.list.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
            win.list.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 28)
            win.again = W.Check(body, {
                text = { "다시 보지 않기", "Don't show again" },
                get = function() return ns.db ~= nil and ns.db.bisInfoHidden == true end,
                set = function(on)
                    if ns.db then ns.db.bisInfoHidden = on and true or nil end
                end,
            })
            win.again:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
        end,
        refresh = function(win)
            win.list:SetItems(build())
            win.again:Sync()
        end,
        onShow = function(win) attach(win.frame) end,
    })
    return window
end

function Criteria.IsOpen()
    return window ~= nil and window:IsOpen()
end

function Criteria.Open()
    return describe():Open()
end

function Criteria.Close()
    if window then window:Close() end
end

function Criteria.Toggle()
    if Criteria.IsOpen() then
        Criteria.Close()
        return false
    end
    Criteria.Open()
    return true
end
