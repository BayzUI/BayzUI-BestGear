local ADDON, ns = ...

local type, tonumber, select, unpack, pcall = type, tonumber, select, unpack, pcall
local format = string.format

local Text = {}
ns.Text = Text

local SUPPORTED = {
    koKR = true, enUS = true, deDE = true, frFR = true, esES = true, esMX = true, ruRU = true, zhCN = true, zhTW = true,
}
local ALIASES = {
    ko = "koKR", kokr = "koKR",
    en = "enUS", enus = "enUS", engb = "enUS",
    de = "deDE", dede = "deDE",
    fr = "frFR", frfr = "frFR",
    es = "esES", eses = "esES", esmx = "esMX",
    ru = "ruRU", ruru = "ruRU",
    cn = "zhCN", zhcn = "zhCN",
    tw = "zhTW", zhtw = "zhTW",
}

ns.LANGUAGE_OPTIONS = {
    { code = nil, ko = "자동", en = "Auto" },
    { code = "koKR", ko = "한국어", en = "한국어" },
    { code = "enUS", ko = "English", en = "English" },
    { code = "deDE", ko = "Deutsch", en = "Deutsch" },
    { code = "frFR", ko = "Français", en = "Français" },
    { code = "esES", ko = "Español", en = "Español" },
    { code = "ruRU", ko = "Русский", en = "Русский" },
    { code = "zhCN", ko = "简体中文", en = "简体中文" },
    { code = "zhTW", ko = "繁體中文", en = "繁體中文" },
}

local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

local function lowerLatin(letter) return string.char(letter:byte() + 32) end

function ns.NormalizeLang(code)
    if code == nil then return nil, true end
    if type(code) ~= "string" or isSecret(code) then return nil, false end
    code = code:gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")
    if code == "" or code == "자동" then return nil, true end
    code = code:gsub("[A-Z]", lowerLatin)
    if code == "auto" then return nil, true end
    local locale = ALIASES[code]
    return locale, locale ~= nil
end

function Text.Client()
    local locale = type(GetLocale) == "function" and GetLocale() or nil
    if locale == "enGB" then return "enUS" end
    if type(locale) == "string" and SUPPORTED[locale] then return locale end
    return "enUS"
end

local chosen
local active = Text.Client()

function ns.GetActiveLocale() return active end

local function apply(choice)
    chosen = choice
    local now = choice or Text.Client()
    if now == active then return false end
    active = now
    ns.Core.Tell("language", now)
    return true
end

function ns.SetLang(code)
    local locale, known = ns.NormalizeLang(code)
    if not known then return false end
    if ns.db then ns.db.lang = locale end
    return apply(locale)
end

function ns.T(ko, en)
    if active == "koKR" then return ko or en end
    if active ~= "enUS" then
        local all = ns.Languages
        if type(all) == "table" then
            local sentences = all[active] or (active == "esMX" and all.esES) or nil
            local text = type(sentences) == "table" and sentences[ko] or nil
            if type(text) == "string" and text ~= "" then return text end
        end
    end
    return en or ko
end

local INT_MAX, INT_MIN = 2147483647, -2147483648

function Text.Whole(v)
    if isSecret(v) then return v end
    if type(v) == "string" then v = tonumber(v) or v end
    if type(v) ~= "number" then return v end
    if v ~= v then return 0 end
    if v > INT_MAX then return INT_MAX elseif v < INT_MIN then return INT_MIN end
    return v
end
local whole = Text.Whole

local WHOLE = { d = true, i = true, u = true, c = true, x = true, X = true, o = true }
local plans = {}

local function planOf(fmt)
    local plan = plans[fmt]
    if plan ~= nil then return plan end
    local slots, count, nextArg, at = {}, 0, 1, 1
    while true do
        local start = fmt:find("%", at, true)
        if not start then break end
        if fmt:sub(start + 1, start + 1) == "%" then
            at = start + 2
        else
            local index, conv, stop = fmt:match("^(%d+)%$[-+ #0]*%d*%.?%d*(%a)()", start + 1)
            if not index then conv, stop = fmt:match("^[-+ #0]*%d*%.?%d*(%a)()", start + 1) end
            if not conv then break end
            local slot
            if index then
                slot = tonumber(index)
            else
                slot, nextArg = nextArg, nextArg + 1
            end
            if WHOLE[conv] then
                count = count + 1
                slots[count] = slot
            end
            at = stop
        end
    end
    plan = count > 0 and slots or false
    plans[fmt] = plan
    return plan
end

local function fill(fmt, ...)
    local plan = planOf(fmt)
    if not plan then return format(fmt, ...) end
    local n = select("#", ...)
    if n == 1 and plan[1] == 1 then return format(fmt, whole((...))) end
    local args = { ... }
    for i = 1, #plan do
        local slot = plan[i]
        if slot <= n then args[slot] = whole(args[slot]) end
    end
    return format(fmt, unpack(args, 1, n))
end

function ns.F(ko, en, ...)
    local fmt = ns.T(ko, en)
    if active ~= "koKR" and active ~= "enUS" and en and fmt ~= en then

        local ok, text = pcall(fill, fmt, ...)
        if ok then return text end
        fmt = en
    end
    return fill(fmt, ...)
end

ns.Core.Ready(function()
    local saved = ns.db and ns.db.lang
    if saved ~= nil then apply((ns.NormalizeLang(saved))) end
end)
