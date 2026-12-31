local ADDON, ns = ...

local type, pairs, tostring, tonumber, pcall = type, pairs, tostring, tonumber, pcall
local find, gsub, byte, char = string.find, string.gsub, string.byte, string.char
local floor, concat, insert = math.floor, table.concat, table.insert

local Core = ns.Core

local Search = {}
ns.Search = Search

local W

local NAME = "BayzUIBestGearSearchFrame"
local WIDTH, HEIGHT = 780, 640
local DETAIL_W = 320
local TOP, FOOT = 116, 26
local ROW = 36
local SHOWN = 150
local JOB, TYPING = "search", "search.typed"
local TOPICS = { "ranking", "outfit", "sources", "spec", "level", "catalog", "view", "wishlist" }
local QUALITIES = {
    { 1, "일반", "Common" }, { 2, "고급", "Uncommon" }, { 3, "희귀", "Rare" }, { 4, "영웅", "Epic" },
    { 5, "전설", "Legendary" },
}
local KINDS = {
    { "drop", "드랍", "Drop" }, { "quest", "퀘스트", "Quest" }, { "craft", "제작", "Crafted" },
    { "vendor", "상점", "Vendor" },
}

local ARMOUR, WEAPON = 4, 2
local MATERIALS = { 1, 2, 3, 4, 6 }
local WEAPONS = { 7, 8, 0, 1, 4, 5, 15, 13, 6, 10, 2, 18, 3, 16, 19 }

local STATS = {
    { "str" }, { "agi" }, { "sta" }, { "int" }, { "spi" }, { "ap", "rap", "feralAp" },
    { "sp", "spDamage", "spArcane", "spFire", "spFrost", "spNature", "spShadow", "spHoly" }, { "heal", "sp" },
    { "mp5" }, { "crit", "spellCrit" }, { "hit", "spellHit" }, { "haste", "spellHaste" }, { "expertise" },
    { "def" }, { "dodge" }, { "parry" }, { "block", "blockValue" },
    { "resist", "resArcane", "resFire", "resFrost", "resNature", "resShadow", "resHoly" },
}

local window
local filter = {}
local found = { rows = {}, total = 0, missed = 0, waiting = 0, hidden = 0, unknown = 0, state = "idle", walked = false }
local picked

local function defaults()
    filter.text, filter.low, filter.high, filter.noReq = "", 0, ns.Rules.caps.level, true
    filter.quality = { [2] = true, [3] = true, [4] = true, [5] = true }
    filter.kinds = { drop = true, quest = true, craft = true, vendor = true }
    filter.mine, filter.group = false, nil
    filter.material, filter.weapon, filter.stat, filter.set = nil, nil, nil, false
end

local function small(letter) return char(byte(letter) + 32) end

local function fold(text)
    return (gsub(text, "[A-Z]", small))
end

local function trim(text)
    text = gsub(text, "^[ \t]+", "")
    return (gsub(text, "[ \t]+$", ""))
end

local function before(a, b)
    if a.req ~= b.req then return a.req > b.req end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
    return a.id < b.id
end

local function take(row)
    local rows = found.rows
    found.total = found.total + 1
    local n = #rows
    if n >= SHOWN and not before(row, rows[n]) then return false end
    local low, high = 1, n + 1
    while low < high do
        local middle = floor((low + high) / 2)
        if before(row, rows[middle]) then high = middle else low = middle + 1 end
    end
    insert(rows, low, row)
    if n >= SHOWN then rows[n + 1] = nil end
    return true
end

local function gives(stats, keys)
    if type(stats) == "table" then
        for i = 1, #keys do
            if (stats[keys[i]] or 0) ~= 0 then return true end
        end
        return false
    end
    local text = "," .. stats
    for i = 1, #keys do
        if find(text, "," .. keys[i] .. "=", 1, true) then return true end
    end
    return false
end

local function passes(entry, id, want)
    local req = entry.req or 0
    if req <= 0 then
        if not want.noReq then return false end
    elseif req < want.low or req > want.high then
        return false
    end
    local quality = entry.quality or (_G.BayzUICatalogV1 and _G.BayzUICatalogV1.quality(id))
    if quality and not want.quality[quality] then return false end
    if want.mine then
        local player = ns.player
        local ok, why = ns.Catalog.Usable(entry, player.class, player.level)
        if ok ~= true and why ~= "req" then return false end
    end
    if want.set and (entry.setID or 0) <= 0 then return false end
    local name, stats, classID, subID
    if want.material or want.weapon or want.stat then name, stats, classID, subID = ns.Stats.Brief(id) end
    if want.material or want.weapon then
        if entry.classID ~= nil then classID, subID = entry.classID, entry.subID end
        if not ((want.material and classID == ARMOUR and subID == want.material)
            or (want.weapon and classID == WEAPON and subID == want.weapon)) then return false end
    end
    if want.stat then
        if not stats then
            local rec = ns.Stats.Item(id, false)
            stats = rec and rec.stats
        end
        if not stats or not gives(stats, want.stat) then return false end
    end
    local Sources = ns.Sources
    local rows = Sources.Of(id)
    local known, open = false, false
    for i = 1, rows and #rows or 0 do
        local row = rows[i]
        if row.kind ~= "unknown" then
            known = true
            if want.kinds[row.kind] and Sources.Open(row, id) then open = true end
        end
    end
    if known then return open end
    return ns.db ~= nil and ns.db.unknownItems == true
end

-- Why a piece whose name or source was typed is not listed: "filter" (another filter would show it), "unknown" (nobody
-- knows where it comes from, and the settings hide those), or nil when it cannot be had at all yet.
local function whyHidden(id)
    local rows = ns.Sources.Of(id)
    local known = false
    for i = 1, rows and #rows or 0 do
        if rows[i].kind ~= "unknown" then
            known = true
            if ns.Sources.Open(rows[i], id) then return "filter" end
        end
    end
    if known then return nil end
    return ns.db ~= nil and ns.db.unknownItems == true and "filter" or "unknown"
end

local function rowOf(entry, id)
    return { id = id, req = entry.req or 0, ilvl = entry.ilvl or 0,
        quality = entry.quality or (_G.BayzUICatalogV1 and _G.BayzUICatalogV1.quality(id)) or 0 }
end

local function show()
    if window then window:Refresh() end
end

local function run(job, want)
    local Catalog, Sources = ns.Catalog, ns.Sources

    Catalog.Ensure()
    Sources.Prepare()
    while Catalog.State() == "building" or not Sources.Ready() do job:Pause(0.1) end

    local needle = fold(trim(want.text))
    local seen, unnamed = {}, {}
    local groups = ns.Rules.groups
    for g = 1, #groups do
        local key = groups[g].key
        local ids = (want.group == nil or want.group == key) and Catalog.Ids(key) or nil
        local changed = false
        for i = 1, ids and #ids or 0 do
            local id = ids[i]
            if not seen[id] then
                seen[id] = true
                local entry = Catalog.Get(id)
                if entry and passes(entry, id, want) then
                    if needle == "" or find(Sources.Text.Search(id), needle, 1, true) then
                        if take(rowOf(entry, id)) then changed = true end
                    else
                        local name = ns.Stats.Brief(id)
                        if name and name ~= "" then
                            if find(fold(name), needle, 1, true) and take(rowOf(entry, id)) then changed = true end
                        else
                            unnamed[#unnamed + 1] = id
                        end
                    end
                elseif entry and needle ~= "" then
                    local hit = find(Sources.Text.Search(id), needle, 1, true)
                    if not hit then
                        local name = ns.Stats.Brief(id)
                        hit = name and find(fold(name), needle, 1, true)
                    end
                    local why = hit and whyHidden(id)
                    if why == "filter" then
                        found.hidden, changed = found.hidden + 1, true
                    elseif why then
                        found.unknown, changed = found.unknown + 1, true
                    end
                end
            end
            job:Pause()
        end
        if changed then show() end
    end

    found.walked, found.missed, found.waiting = true, #unnamed, 0
    found.state = "done"
    show()
end

local function clear()
    found.rows, found.total, found.missed, found.waiting, found.walked = {}, 0, 0, 0, false
    found.hidden, found.unknown = 0, 0
end

function Search.Find()
    Core.Cancel(TYPING)
    if not Search.IsOpen() then return false end
    clear()
    found.state = "running"

    local want = { text = filter.text, low = filter.low, high = filter.high, noReq = filter.noReq, mine = filter.mine,
        group = filter.group, quality = {}, kinds = {}, material = filter.material, weapon = filter.weapon,
        stat = filter.stat and STATS[filter.stat] or nil, set = filter.set }
    for key, on in pairs(filter.quality) do want.quality[key] = on end
    for key, on in pairs(filter.kinds) do want.kinds[key] = on end
    Core.Job(JOB, function(job) run(job, want) end, { combat = "slow" })
    window:RefreshNow()
    return true
end

function Search.Stop()
    if found.state ~= "running" then return false end
    Core.Cancel(JOB)
    found.state, found.waiting = "stopped", 0
    if window then window:RefreshNow() end
    return true
end

function Search.State()
    return found.state, found.total, #found.rows, found.missed
end

local function changed()
    if not Search.IsOpen() then return end
    Core.Defer(TYPING, Search.Find, 0.3)
end

local function put(owner, name, words)
    if owner.shown[name] == words then return end
    owner.shown[name] = words
    owner[name]:SetText(words or "")
end

local function rowCreate(row)
    row.shown = {}
    row.cell = W.Item(row, { size = 16, width = 300, height = 18 })
    row.cell:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -1)
    row.cell:SetPoint("RIGHT", row, "RIGHT", -156, 0)
    row.req = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.req:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -4)
    row.req:SetWidth(150)
    row.req:SetJustifyH("RIGHT")
    row.req:SetWordWrap(false)
    row.source = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.source:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 25, 3)
    row.source:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 3)
    row.source:SetJustifyH("LEFT")
    row.source:SetWordWrap(false)
end

local function rowDraw(row, item)
    if row.shown.cell ~= item.id then
        row.shown.cell = item.id
        row.cell:SetItem(item.id)
    end
    local words = item.req > 0 and ns.F("요구 %d", "Req. %d", item.req) or ns.T("요구 없음", "No level req.")
    if item.ilvl > 0 then words = words .. " · " .. ns.T("아이템 레벨", "Item Level") .. " " .. item.ilvl end
    put(row, "req", words)
    local src = ns.Sources.Text.Compact(ns.Sources.Primary(item.id), item.id) or ""
    if ns.Forever and type(ns.Forever.FormatMarketPriceBadge) == "function" then
        local priceBadge = ns.Forever.FormatMarketPriceBadge(item.id, nil, nil, true)
        if priceBadge then
            src = (src ~= "" and (src .. " · ") or "") .. priceBadge
        end
    end
    put(row, "source", src)
end

local function rowClear(row)
    row.shown.cell = nil
    row.cell:SetItem(nil)
end

local function view()
    local main = ns.Window
    if type(main) == "table" and type(main.View) == "function" then return main.View() end
    return ns.player.class, (ns.Score.Active())
end

local function detailLines(id)
    local main = ns.Window
    if not (id and type(main) == "table" and type(main.Detail) == "function") then return {} end
    local class, spec = view()
    local row, st = { id = id }, nil
    local rank = ns.Ranking
    if type(rank) == "table" and type(rank.Rank) == "function" and not ns.viewClass then
        local ok, place, complete, bis = Core.Call(rank.Rank, spec, id)
        if ok then
            row.rank, row.bis = place, bis
            st = { complete = complete and true or false }
        end
    end
    local ok, lines = Core.Call(main.Detail, row, st, class, spec, ns.viewClass ~= nil)
    return ok and type(lines) == "table" and lines or {}
end

local function clickRow(item, mouseButton)
    if mouseButton == "RightButton" then
        if type(ns.OpenInMapFinder) == "function" then
            Core.Call(ns.OpenInMapFinder, ns, item.id, { src = ns.Sources.Of(item.id) or {} }, nil)
        end
        return
    end
    if ns.Window and ns.Window.ModifiedItem and ns.Window.ModifiedItem(item) then return end
    picked = item.id
    window.list:Select(item.id, true)
    window:RefreshNow()
end

local function check(parent, ko, en, get, set, width)
    return W.Check(parent, { text = { ko, en }, width = width, get = get, set = function(on)
        set(on)
        changed()
    end })
end

local function groupEntries()
    local entries = { { value = false, text = ns.T("전체", "All") } }
    local groups = ns.Rules.groups
    for i = 1, #groups do entries[#entries + 1] = { value = groups[i].key, text = ns.T(groups[i].ko, groups[i].en) } end
    return entries
end

local function kindEntries(classID, list)
    local entries = { { value = false, text = ns.T("전체", "All") } }
    local named = C_Item and C_Item.GetItemSubClassInfo
    for i = 1, #list do
        local ok, name = pcall(named, classID, list[i])
        name = ok and Core.Str(name) or nil
        if name and name ~= "" then entries[#entries + 1] = { value = list[i], text = name } end
    end
    return entries
end

local function statEntries()
    local entries = { { value = false, text = ns.T("전체", "All") } }
    for i = 1, #STATS do
        local key = STATS[i][1]
        entries[#entries + 1] = { value = i,
            text = key == "resist" and ns.T("저항력", "Resistance") or ns.Stats.Label(key) }
    end
    return entries
end

local function syncFilters(win)
    if win.text:GetText() ~= filter.text then win.text:SetText(filter.text) end
    win.low:Sync()
    win.high:Sync()
    for i = 1, #win.checks do win.checks[i]:Sync() end
    win.group:Sync()
    win.material:Sync()
    win.weapon:Sync()
    win.stat:Sync()
end

local function build(win, _, body)
    W = ns.Widgets
    win.shown, win.checks = {}, {}

    win.text = W.Input(body, { width = 230, height = 22, maxLetters = 60, placeholder = { "아이템/보스 검색", "Search item/boss" },
        onChange = function(text, byUser)
            if not byUser then return end
            filter.text = text or ""
            changed()
        end,
        onEnter = function() Search.Find() end })
    win.text:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    local levels = W.Label(body, { "요구 레벨", "Required level" })
    levels:SetPoint("LEFT", win.text, "RIGHT", 12, 0)
    local top = ns.Rules.caps.level
    win.low = W.Number(body, { min = 0, max = top, width = 92, get = function() return filter.low end,
        set = function(value)
            filter.low = value
            if filter.high < value then filter.high = value end
            win.high:Sync()
            changed()
        end })
    win.low.frame:SetPoint("LEFT", levels, "RIGHT", 6, 0)
    local dash = W.Label(body, "~")
    dash:SetPoint("LEFT", win.low.frame, "RIGHT", 4, 0)
    win.high = W.Number(body, { min = 0, max = top, width = 92, get = function() return filter.high end,
        set = function(value)
            filter.high = value
            if filter.low > value then filter.low = value end
            win.low:Sync()
            changed()
        end })
    win.high.frame:SetPoint("LEFT", dash, "RIGHT", 4, 0)
    local noReq = check(body, "레벨 제한 없음 포함", "Include no level req",
        function() return filter.noReq end, function(on) filter.noReq = on end, 170)
    noReq:SetPoint("LEFT", win.high.frame, "RIGHT", 10, 0)
    win.checks[#win.checks + 1] = noReq

    local quality = W.Label(body, { "등급", "Quality" })
    quality:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -32)
    local last = quality
    for i = 1, #QUALITIES do
        local q = QUALITIES[i]
        local box = check(body, q[2], q[3], function() return filter.quality[q[1]] == true end,
            function(on) filter.quality[q[1]] = on or nil end, 66)
        box:SetPoint("LEFT", last, last == quality and "RIGHT" or "LEFT", last == quality and 8 or 68, 0)
        win.checks[#win.checks + 1] = box
        last = box
    end
    local kinds = W.Label(body, { "획득처", "Source" })
    kinds:SetPoint("LEFT", last, "LEFT", 76, 0)
    last = kinds
    for i = 1, #KINDS do
        local k = KINDS[i]
        local box = check(body, k[2], k[3], function() return filter.kinds[k[1]] == true end,
            function(on) filter.kinds[k[1]] = on or nil end, 70)
        box:SetPoint("LEFT", last, last == kinds and "RIGHT" or "LEFT", last == kinds and 8 or 72, 0)
        win.checks[#win.checks + 1] = box
        last = box
    end

    local slot = W.Label(body, { "부위", "Slot" })
    slot:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -62)
    win.group = W.Menu(body, { width = 150, maxRows = 17, items = groupEntries,
        get = function() return filter.group or false end,
        set = function(value)
            filter.group = value or nil
            changed()
        end })
    win.group:SetPoint("LEFT", slot, "RIGHT", 8, 0)
    local mine = check(body, "착용 가능한 아이템만", "Wearable items only",
        function() return filter.mine end, function(on) filter.mine = on end, 180)
    mine:SetPoint("LEFT", win.group, "RIGHT", 12, 0)
    win.checks[#win.checks + 1] = mine
    win.reset = W.Button(body, { text = { "초기화", "Reset" }, width = 76, height = 24, onClick = function()
        defaults()
        syncFilters(win)
        Search.Find()
    end })
    win.reset:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -58)
    win.go = W.Button(body, { text = { "검색", "Search" }, width = 76, height = 24, tone = "gold", onClick = function()
        if found.state == "running" then Search.Stop() else Search.Find() end
    end })
    win.go:SetPoint("RIGHT", win.reset, "LEFT", -6, 0)

    local function pick(label, anchor, gap, width, items, get, set)
        local words = W.Label(body, label)
        if anchor then words:SetPoint("LEFT", anchor, "RIGHT", gap, 0) else words:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -92) end
        local menu = W.Menu(body, { width = width, maxRows = 19, items = items, get = get, set = function(value)
            set(value)
            changed()
        end })
        menu:SetPoint("LEFT", words, "RIGHT", 8, 0)
        return menu
    end
    win.material = pick({ "재질", "Armor" }, nil, 0, 110, function() return kindEntries(ARMOUR, MATERIALS) end,
        function() return filter.material or false end, function(value) filter.material = value or nil end)
    win.weapon = pick({ "무기", "Weapon" }, win.material, 12, 140, function() return kindEntries(WEAPON, WEAPONS) end,
        function() return filter.weapon or false end, function(value) filter.weapon = value or nil end)
    win.stat = pick({ "능력치", "Stats" }, win.weapon, 12, 140, statEntries,
        function() return filter.stat or false end, function(value) filter.stat = value or nil end)
    local sets = check(body, "세트 아이템만", "Set items only",
        function() return filter.set end, function(on) filter.set = on end, 150)
    sets:SetPoint("LEFT", win.stat, "RIGHT", 12, 0)
    win.checks[#win.checks + 1] = sets

    local right = W.Panel(body)
    right:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -TOP)
    right:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, FOOT)
    right:SetWidth(DETAIL_W)
    local left = W.Panel(body)
    left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -TOP)
    left:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -8, 0)
    win.list = W.List(left, {
        rowHeight = ROW, window = win, select = false, empty = "",
        create = rowCreate, draw = rowDraw, clear = rowClear, onClick = clickRow,
        tooltip = function(item) return item.id end,
    })
    win.list.frame:SetPoint("TOPLEFT", left, "TOPLEFT", 3, -3)
    win.list.frame:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, 3)
    win.pick = W.Item(right, { size = 20, width = DETAIL_W - 84, height = 22, font = "GameFontNormal", mouse = true })
    win.pick:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -6)
    win.pick:SetPoint("TOPRIGHT", right, "TOPRIGHT", -74, -6)
    win.wishBtn = W.Button(right, {
        text = { "☆ 위시", "☆ Wish" }, width = 64, height = 20, tone = "steel",
        onClick = function()
            if picked and ns.Compare and type(ns.Compare.SetWish) == "function" then
                ns.Compare.SetWish(picked)
                win:RefreshNow()
            end
        end,
        tip = { "선택한 아이템을 위시리스트에 추가/해제합니다.", "Toggle this item in your Wish List." },
    })
    win.wishBtn:SetPoint("TOPRIGHT", right, "TOPRIGHT", -6, -6)
    win.wishBtn:Hide()
    local main = ns.Window
    if type(main) == "table" and type(main.DetailList) == "function" then
        win.lines = main.DetailList(right, win)
        win.lines.frame:SetPoint("TOPLEFT", right, "TOPLEFT", 3, -34)
        win.lines.frame:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -3, 3)
    end

    win.status = W.Label(body, nil, "GameFontDisableSmall")
    win.status:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 4)
    win.status:SetWordWrap(false)
    win.alpha = W.Slider(body, { min = 0.3, max = 1, step = 0.05, width = 190, valueWidth = 40,
        text = { "배경 불투명도", "Background opacity" },
        format = function(value) return floor(value * 100 + 0.5) .. "%" end,
        get = function() return ns.db and tonumber(ns.db.searchAlpha) or 0.92 end,
        set = function(value)
            if ns.db then ns.db.searchAlpha = value end
            win:ApplyAlpha()
        end })
    win.alpha.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
    local opacity = W.Label(body, { "배경 불투명도", "Background opacity" }, "GameFontDisableSmall")
    opacity:SetPoint("RIGHT", win.alpha.frame, "LEFT", -6, 0)
    win.status:SetPoint("RIGHT", opacity, "LEFT", -10, 0)
end

local function hiddenWords(parts)
    if found.hidden > 0 then
        parts[#parts + 1] = ns.F("조건에 가려진 아이템 %d개", "%d hidden by the filters", found.hidden)
    end
    if found.unknown > 0 then
        parts[#parts + 1] = ns.F("획득처를 몰라 숨긴 아이템 %d개", "%d hidden: source unknown", found.unknown)
    end
    return parts
end

local function statusWords()
    local parts = {}
    local shown = #found.rows
    if found.state == "running" then
        if found.waiting > 0 then
            parts[1] = ns.F("%d개 불러오는 중...", "Loading %d items...", found.waiting)
        else
            parts[1] = ns.T("아이템 정보를 불러오는 중입니다...", "Loading item info...")
        end
    elseif found.state == "stopped" then
        parts[1] = ns.T("중지됨", "Stopped")
    end
    if found.total > shown then
        parts[#parts + 1] = ns.F("%d개 중 %d개 표시", "%d items (first %d shown)", found.total, shown)
    elseif shown > 0 then
        parts[#parts + 1] = ns.F("%d개", "%d items", shown)
    end
    if found.missed > 0 then
        parts[#parts + 1] = ns.F("%d개는 불러오지 못해 제외했습니다", "%d could not be loaded and were left out", found.missed)
    end
    hiddenWords(parts)
    return concat(parts, " · ")
end

local function refresh(win)
    local running = found.state == "running"
    if win.shown.running ~= running then
        win.shown.running = running
        if running then win.go:SetLabel("중지", "Stop") else win.go:SetLabel("검색", "Search") end
    end
    local rows = found.rows
    win.list:SetItems(rows)

    local there = picked ~= nil and found.state == "running" and not found.walked
    for i = 1, #rows do
        if there then break end
        there = rows[i].id == picked
    end
    if not there then picked = nil end
    win.list:Select(picked, true)

    local empty
    if #rows > 0 then
        empty = nil
    elseif found.state == "running" then
        empty = { "아이템 정보를 불러오는 중입니다...", "Loading item info..." }
    elseif found.state == "idle" then
        empty = { "조건을 고르면 해당하는 아이템이 모두 표시됩니다.", "Pick filters to list every matching item." }
    else
        empty = { "검색 결과가 없습니다.", "No results." }
    end
    local hidden = found.state ~= "running" and #rows == 0 and found.hidden + found.unknown > 0
    local key = (empty and empty[1] or "") .. (hidden and found.hidden .. "/" .. found.unknown or "")
    if win.shown.empty ~= key then
        win.shown.empty = key
        if hidden then
            W.SetText(win.list.none, function() return ns.T(empty[1], empty[2]) .. "\n" .. concat(hiddenWords({}), "\n") end)
        elseif empty then W.SetText(win.list.none, empty[1], empty[2]) else W.SetText(win.list.none, nil) end
    end

    if win.shown.pick ~= picked then
        win.shown.pick = picked
        win.pick:SetItem(picked)
    end
    if win.wishBtn then
        if win.wishBtn:IsShown() ~= (picked ~= nil) then win.wishBtn:SetShown(picked ~= nil) end
        if picked then
            local wished = (ns.Compare and type(ns.Compare.IsWish) == "function" and ns.Compare.IsWish(picked))
                or (ns.Forever and type(ns.Forever.IsWishlisted) == "function" and ns.Forever.IsWishlisted(picked))
            win.wishBtn.text:SetText(wished and ("|cffffd35f" .. ns.T("★ 위시됨", "★ Wished") .. "|r") or ns.T("☆ 위시", "☆ Wish"))
        end
    end
    if win.lines then win.lines:SetItems(detailLines(picked)) end
    put(win, "status", statusWords())
end

local function notice(_, topic, a)
    if topic == "catalog" then return found.state == "idle" end
    if topic == "sources" then return a == nil or a == picked end
    return picked ~= nil
end

local function describe()
    if window then return window end
    W = ns.Widgets
    defaults()
    window = W.Window({
        name = NAME, title = { "아이템 검색", "Item search" }, width = WIDTH, height = HEIGHT, strata = "DIALOG",
        posKey = "searchPoint", alphaKey = "searchAlpha",
        resize = { key = "searchSize", minW = WIDTH, minH = 440, maxW = 1600, maxH = 1200 },
        topics = TOPICS, notice = notice, build = build, refresh = refresh,
        onShow = function(win)
            ns.Stats.Watch("search", true)
            syncFilters(win)
            win.alpha:Sync()
        end,
        onHide = function(win)
            ns.Stats.Watch("search", false)
            Core.Cancel(JOB)
            Core.Cancel(TYPING)
            clear()
            found.state, picked = "idle", nil
            win.shown.pick = nil
            win.pick:SetItem(nil)
            win.text:ClearFocus()
        end,
    })
    return window
end

function Search.IsOpen()
    return window ~= nil and window:IsOpen()
end

function Search.Open(text)
    local win = describe()
    if type(text) == "string" then filter.text = trim(text) end
    local was = win:IsOpen()
    local frame = win:Open()
    if was then syncFilters(win) end
    Search.Find()
    return frame
end

function Search.Close()
    if window then window:Close() end
end

function Search.Toggle()
    if Search.IsOpen() then
        Search.Close()
        return false
    end
    Search.Open()
    return true
end
