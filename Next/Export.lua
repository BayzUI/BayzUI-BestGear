local ADDON, ns = ...

local type, pairs, tostring, tonumber = type, pairs, tostring, tonumber
local sort, concat = table.sort, table.concat

local Core = ns.Core

local Export = {}
ns.Export = Export

local W

local NAME = "BayzUIBestGearExport"
local WIDTH, HEIGHT = 560, 360
local KINDS = { "drops", "quests", "vendors", "craft" }
local WHEEL = 40

local window

local function field(value)
    if value == nil then return "" end
    local words = Core.Str(value) or tostring(Core.Num(value) or "")
    return (words:gsub("[\1-\31\127]", " "))
end

function Export.Text()
    local learned = ns.db and ns.db.learned
    local lines, n = {}, 0
    if type(learned) ~= "table" then return "", 0 end
    for k = 1, #KINDS do
        local kind = KINDS[k]
        local book = learned[kind]
        local ids = {}
        if type(book) == "table" then
            for id in pairs(book) do
                if type(id) == "number" then ids[#ids + 1] = id end
            end
        end
        sort(ids)
        for i = 1, #ids do
            local id = ids[i]
            local records = book[id]
            for j = 1, type(records) == "table" and #records or 0 do
                local record = records[j]
                if type(record) == "table" then
                    n = n + 1
                    local head = kind .. "\t" .. tostring(id)
                    if kind == "quests" then
                        lines[n] = head .. "\t" .. field(record.qid) .. "\t" .. field(record.title)
                    elseif kind == "craft" then
                        lines[n] = head
                    else
                        lines[n] = head .. "\t" .. field(record.inst or record.zone) .. "\t" .. field(record.boss)
                            .. "\t" .. field(record.npc)
                    end
                end
            end
        end
    end
    return concat(lines, "\n"), n
end

local function fill(win)
    local words, records = Export.Text()
    win.words = words
    win.box:SetText(words)
    win.box:SetCursorPosition(0)
    win.scroll:SetVerticalScroll(0)
    if records > 0 then
        W.SetText(win.count, "게임에서 직접 기록한 획득처: %d건", "Sources recorded in game: %d", records)
        win.box:SetFocus()
        win.box:HighlightText()
    else
        W.SetText(win.count, "아직 기록한 획득처가 없습니다.", "No sources recorded yet.")
    end
end

local function describe()
    if window then return window end
    W = ns.Widgets
    window = W.Window({
        name = NAME, title = { "기록한 획득처 (Ctrl+A, Ctrl+C로 복사)", "Recorded sources (Ctrl+A, Ctrl+C to copy)" },
        width = WIDTH, height = HEIGHT, strata = "DIALOG",
        build = function(win, _, body)
            win.count = W.Label(body, nil, "GameFontHighlightSmall")
            win.count:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
            local panel = W.Panel(body)
            panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -20)
            panel:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
            local scroll = CreateFrame("ScrollFrame", nil, panel)
            scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -6)
            scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -6, 6)
            scroll:EnableMouseWheel(true)
            scroll:SetScript("OnMouseWheel", function(self, delta)
                local most = self:GetVerticalScrollRange() or 0
                local to = (self:GetVerticalScroll() or 0) - (tonumber(delta) or 0) * WHEEL
                if to > most then to = most end
                if to < 0 then to = 0 end
                self:SetVerticalScroll(to)
            end)
            local box = CreateFrame("EditBox", nil, scroll)
            box:SetMultiLine(true)
            box:SetAutoFocus(false)
            box:SetFontObject("ChatFontNormal")
            box:SetWidth(WIDTH - 2 * W.PAD - 16)
            box:SetScript("OnEscapePressed", function() win:Close() end)

            box:SetScript("OnTextChanged", function(self, byUser)
                if byUser and win.words and self:GetText() ~= win.words then
                    self:SetText(win.words)
                    self:HighlightText()
                end
            end)
            scroll:SetScrollChild(box)

            scroll:EnableMouse(true)
            scroll:SetScript("OnMouseDown", function() box:SetFocus() end)
            win.scroll, win.box = scroll, box
        end,
        refresh = fill,
        onHide = function(win)
            if not win.box then return end
            win.words = nil
            win.box:ClearFocus()
            win.box:SetText("")
        end,
    })
    return window
end

function Export.IsOpen()
    return window ~= nil and window:IsOpen()
end

function Export.Open()
    return describe():Open()
end

function Export.Close()
    if window then window:Close() end
end

function Export.Toggle()
    if Export.IsOpen() then
        Export.Close()
        return false
    end
    Export.Open()
    return true
end
