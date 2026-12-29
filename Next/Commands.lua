local ADDON, ns = ...

local type, pairs, next, tonumber, tostring, rawget, pcall = type, pairs, next, tonumber, tostring, rawget, pcall
local floor, format, match, find, gsub, sub = math.floor, string.format, string.match, string.find, string.gsub, string.sub
local concat, remove, sort = table.concat, table.remove, table.sort

local Core = ns.Core

local Commands = {}
ns.Commands = Commands

local PREFIX = "|cffF1BD57BayzUI - Best Gear|r: "
local SET_JOB = "bzset"
local SET_ROUNDS = 16
local LANG_USAGE = "/bzgear lang auto | ko | en | de | fr | es | ru | cn | tw"

local function say(text) print(PREFIX .. tostring(text)) end

local function onOff(on)
    return on and ns.T("켜짐", "On") or ns.T("꺼짐", "Off")
end

local function small(letter) return string.char(letter:byte() + 32) end

local function trim(text)
    text = gsub(text, "^ +", "")
    return (gsub(text, " +$", ""))
end

local function words(text)
    text = type(text) == "string" and not Core.Secret(text) and trim(text) or ""
    local first, rest = match(text, "^([^ ]+) *(.*)$")
    if not first then return "", "", text end
    return gsub(first, "[A-Z]", small), rest, text
end

local function window(name, method, ...)
    local module = ns[name]
    local fn = type(module) == "table" and (module[method] or module.Toggle or module.Open) or nil
    if type(fn) ~= "function" then
        say(ns.T("그 창은 지금 열 수 없습니다.", "That window is not available."))
        return false
    end
    local ok = Core.Call(fn, ...)
    return ok and true or false
end

local function toggle(key, ko, en)
    local db, options = ns.db, ns.Options
    if not (db and options) then return end
    options.Set(key, not db[key])
    say(ns.T(ko, en) .. onOff(db[key]))
end

local QUALITY_LETTERS = { ["하"] = 0, ["일"] = 1, ["녹"] = 2, ["청"] = 3, ["보"] = 4, ["주"] = 5 }
local QUALITY_WORDS = { gray = 0, grey = 0, white = 1, green = 2, blue = 3, rare = 3, epic = 4, purple = 4,
    legendary = 5, orange = 5 }

local function setQualities(rest)
    local options = ns.Options
    if not options then return end
    local lower = gsub(rest, "[A-Z]", small)
    local want, any = {}, false
    for letter, quality in pairs(QUALITY_LETTERS) do
        if find(rest, letter, 1, true) then want[quality], any = true, true end
    end
    for word, quality in pairs(QUALITY_WORDS) do
        if find(lower, word, 1, true) then want[quality], any = true, true end
    end
    if not any then want = { [2] = true, [3] = true, [4] = true } end
    for quality = 0, 5 do options.SetQuality(quality, want[quality] == true) end
    say(ns.T("등급 필터를 바꿨습니다. 예: /bzgear 등급 녹청", "Quality filter changed. Example: /bzgear quality green blue"))
end

local function setRange(low, high)
    local options = ns.Options
    if not options then return end
    local lo, hi = options.SetRange(tonumber(low), tonumber(high))
    say(ns.F("요구 레벨 범위: %d ~ %d", "Required level range: %d - %d", lo, hi))
end

local function setLanguage(rest)
    local code = match(rest, "^([^ ]+)")
    if not code then return say(LANG_USAGE) end
    code = gsub(code, "[A-Z]", small)
    local chosen
    if code ~= "auto" and code ~= "자동" then
        chosen = ns.NormalizeLang(code)
        if not chosen then return say(LANG_USAGE) end
    end
    ns.SetLang(chosen)
    say("Language: " .. (chosen or "auto") .. " (" .. ns.GetActiveLocale() .. ")")
end

local function slots()
    local Ranking = ns.Ranking
    if not Ranking then return end
    local spec = ns.Score.Active()
    local list = Ranking.Slots(spec)
    local waiting = 0
    for i = 1, #list do
        local entry = list[i]
        local group = ns.Rules.Group(entry.group)
        local label = ns.T(group.ko, group.en)
        if not entry.complete then
            waiting = waiting + 1
        elseif entry.best then
            say(label .. ": " .. (entry.best.link or entry.best.name or ("#" .. entry.best.id))
                .. "  " .. ns.F("점수 %+.1f", "Points %+.1f", entry.gain))
        end
    end
    if waiting > 0 then
        say(ns.T("순위 확인 중", "Ranking in progress") .. " (" .. waiting .. ")")
    end
end

local function diagnose()
    local ok, version = pcall(C_AddOns.GetAddOnMetadata, ADDON, "Version")
    local player = ns.player
    say("version " .. tostring(ok and version or "?") .. "  " .. tostring(player.class) .. " " .. tostring(player.level)
        .. "  " .. ns.GetActiveLocale())
    local catalog, sources, stats, ranking = ns.Catalog, ns.Sources, ns.Stats, ns.Ranking
    if catalog then
        local state, done, planned = catalog.State()
        say("catalog " .. tostring(state) .. " " .. tostring(done) .. "/" .. tostring(planned))
    end
    if sources then
        local c = sources.Counts()
        say("sources ready=" .. tostring(c.ready) .. " cached=" .. tostring(c.cached) .. "/" .. tostring(c.limit))
    end
    if stats then
        local have, most = stats.Held()
        local kept, quiet, gone = 0, 0, 0
        if type(stats.Kept) == "function" then kept, quiet, gone = stats.Kept() end
        say("items " .. tostring(have) .. "/" .. tostring(most) .. " waiting=" .. tostring(stats.Waiting())
            .. " kept=" .. tostring(kept) .. " silent=" .. tostring(quiet) .. " missing=" .. tostring(gone))
        if type(stats.Built) == "function" then

            local shipped, absent, usable, sameBuild = stats.Built(true)
            say("shipped records=" .. tostring(shipped) .. " missing=" .. tostring(absent) .. " usable="
                .. tostring(usable) .. " sameBuild=" .. tostring(sameBuild)
                .. (stats.KeepAll() and " keepAll" or ""))
        end
        if type(stats.Unanswered) == "function" then
            local open, ids = stats.Unanswered(12)
            if open > 0 then say("unanswered=" .. tostring(open) .. ": " .. table.concat(ids, " ")) end
        end
    end
    if ranking then
        local c = ranking.Counts()
        local why = {}
        for reason, times in pairs(c.again or {}) do why[#why + 1] = reason .. "=" .. times end
        sort(why)
        say("ranking results=" .. c.results .. " rows=" .. c.rows .. " queued=" .. c.queued .. " builds=" .. c.builds
            .. " items=" .. c.evaluated .. (why[1] and ("  again " .. concat(why, " ")) or ""))
    end
    if ns.Options then
        local lo, hi, automatic = ns.Options.Range()
        say("range " .. lo .. "-" .. hi .. (automatic and " auto" or "") .. "  spec " .. tostring((ns.Score.Active())))
    end
    local waiting, jobs = Core.Pending()
    say("jobs " .. tostring(jobs) .. " deferred " .. tostring(waiting) .. "  combat " .. tostring(Core.InCombat()))

    local spent, frames = Core.Spent()
    local names, parts = {}, {}
    for name in pairs(spent) do names[#names + 1] = name end
    sort(names, function(a, b)
        if spent[a] ~= spent[b] then return spent[a] > spent[b] end
        return a < b
    end)
    for i = 1, #names < 8 and #names or 8 do parts[i] = names[i] .. "=" .. floor(spent[names[i]] + 0.5) end
    say("spent ms " .. (parts[1] and concat(parts, " ") or "-") .. "  frames " .. frames)
end

local function tipState()
    local tips = ns.TipLines
    local db = ns.db
    say("itemTooltip=" .. tostring(db and db.itemTooltip) .. " showEquipCompare=" .. tostring(db and db.showEquipCompare))
    local ok, there = pcall(C_AddOns.IsAddOnLoaded, "BayzUI-Tooltip")
    say("tooltip addon=" .. tostring(ok and there and true or false) .. " linesBy=" .. tostring(ns.tooltipLinesBy))
    if tips then
        local c = tips.Counts()
        local game = rawget(_G, "GameTooltip")
        say("lines drawn=" .. c.drawn .. " built=" .. c.built .. " wanted=" .. tostring(game and tips.Wanted(game) or false))
    end
end

local function why(id)
    local function line(text) say("[why " .. id .. "] " .. text) end
    local catalog, sources = ns.Catalog, ns.Sources
    local entry = catalog and catalog.Get(id) or nil
    if not entry then return line("no gear, or not in the data") end
    local player = ns.player
    local usable, reason = catalog.Usable(entry, player.class, player.level)
    line("group=" .. tostring(entry.group) .. " loc=" .. tostring(entry.loc) .. " req=" .. tostring(entry.req)
        .. " ilvl=" .. tostring(entry.ilvl) .. " quality=" .. tostring(entry.quality)
        .. (entry.rank and (" rank=" .. tostring(entry.rank) .. " (yours " .. tostring(player.rank) .. ")") or ""))
    line("usable=" .. tostring(usable) .. (reason and (" (" .. reason .. ")") or "")
        .. " qualityOn=" .. tostring(entry.quality ~= nil and ns.db.qual[entry.quality] == true))
    if ns.Options then
        local lo, hi = ns.Options.Range()
        line("range=" .. lo .. "-" .. hi)
    end
    local rows, complete = sources.Of(id)
    if not rows then
        line("sources: " .. (complete == false and "loading" or "none"))
    else
        for i = 1, #rows do
            local row = rows[i]
            line("source " .. tostring(row.kind) .. " open=" .. tostring(sources.Open(row, id)) .. " allowed="
                .. tostring(sources.Allowed(row)) .. "  " .. sources.Text.Detailed(row))
        end
        line("sourceAllowed=" .. tostring(sources.ItemAllowed(nil, id, player.level)))
    end
    local ranking, specs = ns.Ranking, ns.Rules.specs[player.class]
    for i = 1, (ranking and specs) and #specs or 0 do
        local rank, done, bis = ranking.Rank(i, id)
        line("rank[" .. specs[i].key .. "]=" .. tostring(rank) .. " complete=" .. tostring(done) .. " bis=" .. tostring(bis))
    end
end

local COLLECT_JOB = "bgf.collect"
local collecting

local keep=false
if ns.Stats then
    function ns.Stats.KeepAll(on)
        if type(on)=="boolean" then keep=on end
        return keep
    end
end
local function report()
    local db=ns.db
    local key="itemStats"
    if db.itemStats~=nil and (type(db.itemStats)~="table" or not db.itemStats.localReport) then key="localCatalogReport" end
    if db[key]==nil then db[key]={localReport=true,items={},quiet={},missing={},round=Core.ServerTime(),n=0,q=0,m=0} end
    local box=db[key]
    if type(box)=="table" and box.localReport and type(box.items)=="table" and type(box.quiet)=="table" and type(box.missing)=="table" then return box end
end
local function remember(c,id,state)
    local box=c.box
    if not box then return end
    local rec=state=="ready" and ns.Stats.Item(id)
    if rec then
        local values={}
        for k,v in pairs(rec.stats or {}) do if type(v)=='number' then values[k]=v end end
        box.items[id]={id=id,name=rec.name,sourceBuild=rec.sourceBuild,round=box.round,
            stats=values,req=rec.req,ilvl=rec.ilvl,quality=rec.quality,equipLoc=rec.equipLoc}
    else box.items[id]=nil end
    box.quiet[id]=state=="silent" and box.round or nil
    box.missing[id]=state=="missing" and box.round or nil
    box.n,box.q,box.m=c.read,c.silent,c.gone
end
local function readLocal(id)
    local rank=ns.Ranking
    if rank and rank.ReadLocal then return rank.ReadLocal(id,4) end
    return ns.Stats.Item(id,4)
end

local function counts(c)
    return "read=" .. c.read .. " missing=" .. c.gone .. " silent=" .. c.silent
end

local function finished(c)
    if c.left == 0 and c.walked and collecting == c then
        say("collect: done, " .. counts(c) .. " (saved at the next /reload)")
        collecting = nil
        keep=false
    end
end

local function collected(id, state)
    local c = collecting
    if not c then return end
    if c.quiet[id] then

        if state == "ready" then
            c.quiet[id], c.silent, c.read = nil, c.silent - 1, c.read + 1
        elseif state == "missing" then
            c.quiet[id], c.silent, c.gone = nil, c.silent - 1, c.gone + 1
        end
        if not c.quiet[id] then remember(c,id,state) end
        return
    end
    if not c.want[id] then return end
    if state == "ready" then
        c.read = c.read + 1
    elseif state == "missing" then
        c.gone = c.gone + 1
    elseif state == "silent" then
        c.silent, c.quiet[id] = c.silent + 1, true
    else
        return
    end
    remember(c,id,state)
    c.want[id] = nil
    c.left = c.left - 1
    finished(c)
end

Core.Listen("item", function(_, id)
    if not (collecting and (collecting.want[id] or collecting.quiet[id])) then return end

    Core.Defer("bgf.collect." .. id, function()
        local c = collecting
        if c and (c.want[id] or c.quiet[id]) then collected(id, select(2, readLocal(id))) end
    end)
end)

local function collectWork(job)
    local catalog, stats = ns.Catalog, ns.Stats
    while catalog.Ensure() == "building" do job:Pause(0.2) end
    local c = { want = {}, quiet = {}, left = 0, total = 0, read = 0, gone = 0, silent = 0 }
    collecting = c
    c.box=report()
    if not c.box then
        collecting,keep=nil,false
        return say("collect: stored report is not readable; the original was preserved")
    end
    local seen={}
    for g = 1, #ns.Rules.groups do
        local ids = catalog.Ids(ns.Rules.groups[g].key) or {}
        for i = 1, #ids do
            local id = ids[i]
            if not seen[id] then
                seen[id]=true
                c.want[id], c.left, c.total = true, c.left + 1, c.total + 1
                collected(id, select(2, readLocal(id)))
            end
            job:Pause()
        end
    end
    c.walked = true
    say("collect: gear=" .. c.total .. " waiting for local data on " .. c.left .. " (/bzgear collect shows the progress)")
    finished(c)
end

local function collect(rest)
    local stats = ns.Stats
    if not (stats and ns.Catalog and type(stats.KeepAll) == "function") then return end
    local word = gsub(trim(rest or ""), "%u", small)
    if word == "stop" or word == "중지" then
        Core.Cancel(COLLECT_JOB)
        collecting = nil
        stats.KeepAll(false)
        return say("collect: stopped")
    end
    if collecting then
        return say("collect: left=" .. collecting.left .. " of " .. collecting.total .. " " .. counts(collecting))
    end
    if Core.Busy(COLLECT_JOB) then return say("collect: preparing the local catalog") end
    stats.KeepAll(true)
    Core.Job(COLLECT_JOB, collectWork)
    return say("collect: reading every piece of gear and keeping it; this takes a few minutes")
end

local function help()
    say(ns.T("/bzgear : 추천 장비 창 열기/닫기", "/bzgear : open / close the gear window"))
    say(ns.T("/bzgear bis : BiS 착용 보기", "/bzgear bis : best-in-slot try-on"))
    say(ns.T("/bzgear config : 설정창", "/bzgear config : settings"))
    say(ns.T("/bzgear find 이름 : 전체 아이템 검색 창", "/bzgear find name : search every item"))
    say(ns.T("/bzgear 20-35 : 요구 레벨 범위 지정", "/bzgear 20-35 : required level range"))
    say(ns.T("/bzgear icon : 아이콘 숨기기 / 보이기", "/bzgear icon : hide / show the icon"))
    say(ns.T("/bzgear reset : 창·아이콘 위치 초기화", "/bzgear reset : reset window and icon positions"))
    say(ns.T("/bzgear diag : 상태 진단", "/bzgear diag : status report"))
end

function Commands.Run(text)
    if not ns.db then return end
    local word, rest, whole = words(text)
    if word == "" then return window("Window", "Toggle") end

    local low, high = match(whole, "^(%d+) *[-~ ] *(%d+)$")
    if low then return setRange(low, high) end
    local percent = match(whole, "^[Cc][Hh][Aa][Nn][Cc][Ee] *([%d%.]+)%%?$") or match(whole, "^확률 *([%d%.]+)%%?$")
    if percent and tonumber(percent) and ns.Options then
        ns.Options.Set("minChance", tonumber(percent))
        return say(format(ns.T("최소 드랍률: %.1f%%", "Lowest drop chance: %.1f%%"), ns.db.minChance))
    end

    if word == "find" or word == "검색" then
        if rest ~= "" then return window("Search", "Open", rest) end
        return window("Search", "Open")
    elseif word == "config" or word == "opt" or word == "options" or word == "settings" or word == "설정" then
        return window("Options", "Toggle")
    elseif word == "bis" or word == "tryon" or word == "착용" then
        return window("TryOn", "Toggle")
    elseif word == "equip" or word == "추천착용" or word == "자동착용" then
        if ns.Recommend and ns.Recommend.EquipBest then return ns.Recommend.EquipBest() end
        return say(ns.T("추천 착용 모듈을 불러오지 못했습니다.", "Equip module unavailable."))
    elseif word == "criteria" or word == "기준" then
        return window("Criteria", "Toggle")
    elseif word == "export" or word == "내보내기" then
        return window("Export", "Toggle")
    elseif word == "sim" or word == "wowsims" or word == "json" then
        if ns.Forever and ns.Forever.OpenSimExportModal then return ns.Forever.OpenSimExportModal(rest ~= "" and rest or nil) end
    elseif word == "wishgui" or word == "위시" then
        if ns.Forever and ns.Forever.OpenWishlistModal then return ns.Forever.OpenWishlistModal() end
    elseif word == "rolls" or word == "roll" or word == "주사위" or word == "입찰" then
        if ns.LootRollBadge and ns.LootRollBadge.ToggleHistory then return ns.LootRollBadge.ToggleHistory() end
    elseif word == "inspect" or word == "살펴보기" then
        if ns.Forever and ns.Forever.InspectMouseover then return ns.Forever.InspectMouseover() end
    elseif word == "donate" or word == "후원" then
        return window("Options", "Donate")
    elseif word == "debug" or word == "diag" or word == "진단" then
        return diagnose()
    elseif word == "collect" or word == "수집" then
        return collect(rest)
    elseif word == "tip" or word == "툴팁" then
        return tipState()
    elseif word == "why" or word == "왜" then
        local id = tonumber(match(rest, "^(%d+)$"))
        if id then return why(id) end
        return say("/bzgear why <item id>")
    elseif word == "reset" or word == "초기화" then
        if ns.Options then ns.Options.ResetPlaces() end
        return say(ns.T("창 위치를 초기화했습니다.", "Window positions reset."))
    elseif word == "auto" or word == "자동" then
        if ns.Options then
            ns.Options.ResetRange()
            local lo, hi = ns.Options.Range()
            say(ns.F("요구 레벨 범위: %d ~ %d", "Required level range: %d - %d", lo, hi))
        end
        return
    elseif word == "craft" or word == "crafting" or word == "제작" then
        return toggle("crafting", "제작템 포함: ", "Crafted items: ")
    elseif word == "quest" or word == "quests" or word == "퀘스트" then
        return toggle("quests", "퀘스트 보상 포함: ", "Quest rewards: ")
    elseif word == "auction" or word == "worlddrop" or word == "월드드랍" or word == "경매장" then
        return toggle("auction", "월드 드랍(저확률 잡몹 드랍) 포함: ", "World drops (rare open-world drops): ")
    elseif word == "new" or word == "신규" then
        return toggle("unknownItems", "신규 아이템(출처 불명) 포함: ", "New items (source unknown): ")
    elseif word == "icon" or word == "아이콘" then
        return toggle("iconShown", "화면 아이콘: ", "Screen icon: ")
    elseif word == "chance" or word == "확률" then
        return say("/bzgear chance 1.5")
    elseif sub(word, 1, 7) == "quality" or sub(word, 1, 6) == "등급" then
        return setQualities(whole)
    elseif word == "slot" or word == "슬롯" then
        return slots()
    elseif word == "lang" or word == "언어" then
        return setLanguage(rest)
    elseif word == "learned" or word == "기록" then
        local count = ns.Learner and ns.Learner.Count() or 0
        return say(ns.F("게임에서 직접 기록한 획득처: 아이템 %d개", "Sources recorded in the game: %d items", count))
    elseif word == "rescan" or word == "재검색" then
        if ns.Sources then ns.Sources.Forget() end
        if ns.Catalog then ns.Catalog.Rebuild() end
        return say(ns.T("신규 아이템을 처음부터 다시 검색합니다.", "Searching for new items from the start."))
    elseif word == "all" or word == "전체" then
        return say(ns.T("기본 데이터 범위는 추출 옵션으로 결정됩니다.", "The data range comes with the addon's data."))
    elseif word == "help" or word == "?" or word == "도움말" then
        return help()
    end
    return window("Window", "Toggle")
end

local function linkOf(id)
    local rec = ns.Stats and ns.Stats.Item(id, 2) or nil
    return rec and (rec.link or ns.Stats.Link(id,rec.name,rec.quality) or rec.name) or ("item:" .. id)
end

function Commands.Wish(text)
    local db, player = ns.db, ns.player
    if not (db and ns.Compare) then return end
    local word, _, whole = words(text)
    if word == "list" or word == "목록" then
        local book = type(db.reviewWishes) == "table" and player.guid and db.reviewWishes[player.guid] or nil
        local ids = {}
        for id, on in pairs(type(book) == "table" and book or {}) do
            if on == true and type(id) == "number" then ids[#ids + 1] = id end
        end
        if #ids == 0 then return say(ns.T("희망 목록이 비었습니다.", "Wish list is empty.")) end
        sort(ids)
        for i = 1, #ids do say(linkOf(ids[i])) end
        return
    end
    local id = tonumber(match(whole, "item:(%d+)")) or tonumber(match(whole, "^(%d+)$"))
    if not id and whole == "" then

        local game = rawget(_G, "GameTooltip")
        if type(game) == "table" then
            local ok, _, _, shown = pcall(TooltipUtil.GetDisplayedItem, game)
            id = ok and Core.Num(shown) or nil
        end
    end
    if not id or not ns.Sources.IsGear(id) then
        return say(ns.T("확인한 장비를 가리킨 뒤 /bzwish 또는 /bzwish list", "Point at a piece of gear, then /bzwish - or /bzwish list"))
    end
    local on = ns.Compare.SetWish(id)
    say((on and ns.T("희망 목록에 추가 ", "Added to wishes ") or ns.T("희망 목록에서 삭제 ", "Removed from wishes ")) .. linkOf(id))
end

function Commands.Spec(text)
    local score, player = ns.Score, ns.player
    if not (ns.db and score and player.class) then return end
    local word = words(text)
    local list = score.Specs(player.class)
    if word == "auto" or word == "자동" then
        score.SetActive(nil)
    elseif word ~= "" then
        local index = tonumber(word)
        if not (index and list[index] and score.SetActive(index)) then return say("/bzspec auto | 1 - " .. #list) end
    end
    local active, source = score.Active()
    say("/bzspec auto" .. (source ~= "manual" and " *" or ""))
    for i = 1, #list do
        say((i == active and "* " or "  ") .. i .. ". " .. list[i].name)
    end
end

local function bagGear(job)
    local list, seen = {}, {}
    local last = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
    for bag = 0, last do
        local ok, size = pcall(C_Container.GetContainerNumSlots, bag)
        size = ok and Core.Num(size) or 0
        for slot = 1, size do
            local found, link = pcall(C_Container.GetContainerItemLink, bag, slot)
            link = found and Core.Str(link) or nil
            local id = link and tonumber(match(link, "item:(%d+)")) or nil
            if id and not seen[link] and ns.Sources.IsGear(id) then
                seen[link] = true
                list[#list + 1] = link
            end
        end
        job:Pause()
    end
    return list
end

local function namesOf(recs)
    if #recs == 0 then return ns.T("빈 슬롯", "Empty slot") end
    local parts = {}
    for i = 1, #recs do parts[i] = recs[i].link or recs[i].name or ("#" .. tostring(recs[i].id)) end
    return concat(parts, " + ")
end

local function searchSet(job)
    local Outfit, Compare, Rules = ns.Outfit, ns.Compare, ns.Rules
    local player = ns.player
    local spec = ns.Score.Active()
    local worn = Outfit.Worn()
    if next(worn.loading) then return say(ns.T("착용 장비 확인 중", "Reading worn gear")) end
    local pool = bagGear(job)
    local items = {}
    for slot, rec in pairs(worn.items) do items[slot] = rec end
    local current = worn
    local opts = { spec = spec, priority = 2 }
    local swaps, skipped, total, waits = {}, {}, 0, 0
    while #swaps < SET_ROUNDS do
        local best, bestRec, bestAt
        local loading = false
        for i = 1, #pool do
            opts.outfit = current
            local result, state = Compare.Item(pool[i], opts)
            if result then
                if result.unscored then
                    skipped[pool[i]] = true
                elseif result.ready and result.best and not result.best.blocked then
                    local option = result.best
                    local need = #option.old == 0 and 0 or (option.prior * Rules.margin.pct + Rules.margin.abs)
                    if option.delta > need and (not best or option.delta > best.delta) then
                        best, bestRec, bestAt = option, result.item, i
                    end
                end
            elseif state == "loading" then
                loading = true
            end
            job:Pause()
            if Outfit.Worn() ~= worn then
                return say(ns.T("장비가 바뀌어 확인을 멈췄습니다. 다시 /bzset", "Gear changed - stopped. Type /bzset again."))
            end
        end
        if loading and waits < 20 then
            waits = waits + 1
            job:Pause(0.25)
        elseif not best then
            break
        else
            local places = Outfit.Placements(current, bestRec, player.class, player.level)
            local place
            for i = 1, #places do
                if places[i].key == best.key then place = places[i] end
            end
            if not place then break end
            for slot, rec in pairs(place.put) do items[slot] = rec end
            for i = 1, place.clear and #place.clear or 0 do items[place.clear[i]] = nil end
            current = Outfit.Make(items)
            swaps[#swaps + 1] = { label = best.label, old = namesOf(best.old), new = bestRec.link or bestRec.name,
                delta = best.delta, sets = best.sets }
            total = total + best.delta
            remove(pool, bestAt)
        end
    end
    if #swaps == 0 then
        say(ns.T("확인한 조합 중 교체 이득이 없습니다.", "No swap among the checked gear is a gain."))
    else
        for i = 1, #swaps do
            local swap = swaps[i]
            say(swap.label .. ": " .. swap.old .. " > " .. tostring(swap.new) .. "  " .. format("%+.1f", swap.delta))
            for j = 1, type(swap.sets) == "table" and #swap.sets or 0 do
                local row = swap.sets[j]
                say("  " .. (row.change > 0 and ns.T("세트 활성", "Set gained") or ns.T("세트 해제", "Set lost"))
                    .. " " .. tostring(row.count) .. ": " .. tostring(row.effect))
            end
        end
        say(ns.F("점수 %+.1f", "Points %+.1f", total))
    end
    local left = 0
    for _ in pairs(skipped) do left = left + 1 end
    if left > 0 then
        say(ns.T("수치로 확인되는 능력치만 비교했습니다. 제외한 장비 ", "Only stats with numbers were compared. Gear left out: ") .. left)
    end
end

function Commands.Set(text)
    if not (ns.db and ns.Compare and ns.Outfit and ns.Sources and ns.player.class) then return end
    local word = words(text)
    if word == "equip" or word == "추천착용" or word == "자동착용" then
        if ns.Recommend and ns.Recommend.EquipBest then ns.Recommend.EquipBest() end
        return
    end
    if word == "stop" or word == "cancel" or word == "취소" or word == "중지" then
        if Core.Busy(SET_JOB) then
            Core.Cancel(SET_JOB)
            say(ns.T("장비 조합 확인을 멈췄습니다.", "Gear check stopped."))
        end
        return
    end
    if Core.InCombat() then return say(ns.T("전투가 끝난 뒤 사용하세요.", "Use this after combat.")) end
    local spec = ns.Rules.Spec(ns.player.class, (ns.Score.Active()))
    say((spec and ns.T(spec.ko, spec.en) or "") .. ns.T(" 장비 조합 확인 중 · 취소 /bzset stop", " - checking gear · cancel: /bzset stop"))
    Core.Job(SET_JOB, searchSet)
end

-- The button of the main window: starts the check, and stops one that is running.
function Commands.ToggleSet() return Commands.Set(Core.Busy(SET_JOB) and "stop" or "") end

SLASH_BAYZUIBESTGEAR1, SLASH_BAYZUIBESTGEAR2 = "/bzgear", "/bgf"
SLASH_BAYZUIBESTGEAR3, SLASH_BAYZUIBESTGEAR4 = "/내템", "/bestgear"
SLASH_BAYZUIREVIEWWISH1 = "/bzwish"
SLASH_BAYZUIREVIEWSPEC1 = "/bzspec"
SLASH_BAYZUIREVIEWSET1 = "/bzset"

SlashCmdList.BAYZUIBESTGEAR = function(text) Core.Call(Commands.Run, text) end
SlashCmdList.BAYZUIREVIEWWISH = function(text) Core.Call(Commands.Wish, text) end
SlashCmdList.BAYZUIREVIEWSPEC = function(text) Core.Call(Commands.Spec, text) end
SlashCmdList.BAYZUIREVIEWSET = function(text) Core.Call(Commands.Set, text) end
