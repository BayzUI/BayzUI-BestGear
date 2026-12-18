local _, ns = ...

local SetBonus = {}
ns.SetBonus = SetBonus

local MAX_ROWS = 4

local function secret(value) return issecretvalue ~= nil and issecretvalue(value) end

local itemSet
function SetBonus.Of(itemID)
    if not itemSet then
        itemSet = {}
        for setID, row in pairs(ns.SetData or {}) do
            for _, id in ipairs(type(row) == "table" and row[3] or {}) do itemSet[id] = setID end
        end
    end
    return itemSet[tonumber(itemID) or 0]
end

function SetBonus.Count(sel)
    local pieces, sample, seen = {}, {}, {}
    for _, entry in pairs(type(sel) == "table" and sel or {}) do
        local id = type(entry) == "table" and tonumber(entry.id) or nil
        local setID = id and SetBonus.Of(id)
        if setID and not seen[id] then
            seen[id] = true
            pieces[setID] = (pieces[setID] or 0) + 1
            sample[setID] = sample[setID] or id
        end
    end
    return pieces, sample
end

function SetBonus.Active(setID, pieces)
    local row = ns.SetData and ns.SetData[setID]
    local on = 0
    for _, need in ipairs(type(row) == "table" and row[2] or {}) do
        if (tonumber(pieces) or 0) >= need then on = on + 1 end
    end
    return on
end

function SetBonus.PatternOf(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local out = fmt:gsub("%%%d?%$?([ds])", "\1%1")
    out = out:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    out = out:gsub("\1d", "(%%d+)"):gsub("\1s", "(.+)")
    return "^" .. out .. "$"
end

local known = {}

function SetBonus.Texts(setID, sampleItem)
    local got = known[setID]
    if got then return got.name, got.texts end
    local row = ns.SetData and ns.SetData[setID]
    local itemID = sampleItem or (type(row) == "table" and row[3] and row[3][1])
    local name, texts, complete = nil, {}, false
    local nameFn = (C_Item and C_Item.GetItemSetInfo) or _G.GetItemSetInfo
    if type(nameFn) == "function" then
        local ok, value = pcall(nameFn, setID)
        if ok and type(value) == "string" and not secret(value) and value ~= "" then name = value end
    end
    local getTip = C_TooltipInfo and C_TooltipInfo.GetItemByID
    if itemID and type(getTip) == "function" then
        local ok, data = pcall(getTip, itemID)
        local lines = ok and type(data) == "table" and type(data.lines) == "table" and data.lines or {}
        local namePattern = SetBonus.PatternOf(_G.ITEM_SET_NAME)
        local grayPattern = SetBonus.PatternOf(_G.ITEM_SET_BONUS_GRAY)
        local onPattern = SetBonus.PatternOf(_G.ITEM_SET_BONUS)
        for _, line in ipairs(lines) do
            local text = type(line) == "table" and line.leftText or nil
            if type(text) == "string" and not secret(text) then
                text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                local _, bonus = nil, nil
                if grayPattern then _, bonus = text:match(grayPattern) end
                if not bonus and onPattern then bonus = text:match(onPattern) end
                if bonus then
                    texts[#texts + 1] = bonus
                elseif not name and namePattern then
                    local setName, have, size = text:match(namePattern)
                    if setName and tonumber(have) and tonumber(size) then name = setName end
                end
            end
        end
        complete = #texts >= #(type(row) == "table" and row[2] or {}) and #texts > 0
    end
    if name and complete then known[setID] = { name = name, texts = texts } end
    return name, texts
end

function SetBonus.Rows(chosen, worn)
    local newPieces, newSample = SetBonus.Count(chosen)
    local oldPieces, oldSample = SetBonus.Count(worn)
    local rows, done = {}, {}
    local function add(setID)
        if done[setID] then return end
        done[setID] = true
        local data = ns.SetData and ns.SetData[setID]
        if type(data) ~= "table" then return end
        local have, had = newPieces[setID] or 0, oldPieces[setID] or 0
        local on, was = SetBonus.Active(setID, have), SetBonus.Active(setID, had)
        if on == 0 and was == 0 then return end
        local name = SetBonus.Texts(setID, newSample[setID] or oldSample[setID])
        local fmt = type(_G.ITEM_SET_NAME) == "string" and _G.ITEM_SET_NAME or "%s (%d/%d)"
        local okLabel, label = pcall(string.format, fmt, name or ("#" .. setID), have, data[1])
        rows[#rows + 1] = { set = setID, name = name, label = okLabel and label or (name or ("#" .. setID)),
            text = on ~= was and string.format("%+d", on - was) or "", up = on >= was,
            have = have, had = had, on = on, was = was, size = data[1] }
    end
    for setID in pairs(newPieces) do add(setID) end
    for setID in pairs(oldPieces) do add(setID) end
    table.sort(rows, function(a, b)
        if (a.on - a.was) ~= (b.on - b.was) then return (a.on - a.was) > (b.on - b.was) end
        if a.on ~= b.on then return a.on > b.on end
        return a.set < b.set
    end)
    for i = #rows, MAX_ROWS + 1, -1 do rows[i] = nil end
    return rows
end

function SetBonus.FillTooltip(tip, row)
    if type(tip) ~= "table" or type(row) ~= "table" then return false end
    local data = ns.SetData and ns.SetData[row.set]
    if type(data) ~= "table" then return false end
    local _, texts = SetBonus.Texts(row.set)
    tip:AddLine(row.label, 1, 0.82, 0)
    local onFmt = type(_G.ITEM_SET_BONUS) == "string" and _G.ITEM_SET_BONUS or "%s"
    local grayFmt = type(_G.ITEM_SET_BONUS_GRAY) == "string" and _G.ITEM_SET_BONUS_GRAY or "(%d) %s"
    for index, need in ipairs(data[2]) do
        local text = texts and texts[index] or "..."
        if (row.have or 0) >= need then
            local ok, line = pcall(string.format, onFmt, text)
            tip:AddLine(ok and line or text, 0.1, 1, 0.1, true)
        else
            local ok, line = pcall(string.format, grayFmt, need, text)
            tip:AddLine(ok and line or text, 0.5, 0.5, 0.5, true)
        end
    end
    return true
end
