--===========================================================================
-- BayzUI shared : Libs/BayzUILook/Look.lua
-- The look of the BayzUI addons: its colours, its art and the drawing helpers
-- every addon uses. The same file ships in each addon that uses it; the newest
-- copy fills the shared table (_G.BayzUILook) and the older copies use it.
--===========================================================================
-- THE LOOK
--   Flat, bright faces: a light band on top, the face, a dark lip below. A thick
--   ink line round every piece and between its parts. White text with an ink
--   outline; the numbers that matter in yellow. Slanted badges, and bars cut
--   into slanted segments. Dark navy ground.
--
--   Look.version, Look.owner (the addon whose copy is in use), Look.hosts[addon] = version
--   Look.ART                       the art folder of the copy in use (ends with a backslash)
--   Look.PLAIN                     a plain white texture
--   Look.FILL                      the face of a bar: light band, face, lip (grey: the colour
--                                  given to the bar multiplies it)
--   Look.INK = { r, g, b }         the line colour
--   Look.COLORS[name] = { r, g, b }    ink night navy slate line white yellow blue orange purple
--                                  cyan teal green red pink gray
--   Look.TONES[name] = { face, light, dark }   blue orange purple green red gray: a plate drawn
--                                  from plain rectangles (face, the band on top, the lip)
--   Look.Color(name) -> r, g, b    of COLORS; white for a name that is not there
--   Look.Fill(statusBar)           gives a status bar the face of this look
--   Look.Text(fontString [, kind [, step | { height = n }]])
--                                  the ink outline, no shadow; kind "number": yellow; "heavy": a
--                                  thick outline. Since version 3 the string takes a derived font
--                                  (Look.Font of its own font object) and is not pinned: it follows
--                                  a later Look.Refont. A string without a font object, or a client
--                                  without CreateFont, gets the face pinned on it as in version 2.
--   Look.Segments(bar, count [, layer, sub]) -> cuts
--                                  count - 1 slanted ink lines over a bar (textures of the bar)
--     cuts:Place(width, height)    for a bar of that size (again when the size changes)
--     cuts:SetShown(on)
--   Look.Badge(host [, tone, layer]) -> badge
--                                  a slanted plate with an ink rim, as two textures of host (the
--                                  caller's own text goes on top: anchor it to badge.face)
--     badge.face, badge.rim        badge:SetSize(width, height)
--     badge:SetPoint(point, relativeTo, relativePoint, x, y)   (one point: the place of the face)
--     badge:SetTone(name)          a name of TONES or COLORS       badge:SetShown(on)
--   Since version 2:
--   Look.Plate(host [, tone]) -> plate
--                                  the face of a button over the whole of host: an ink rim of 2 px,
--                                  the face, a light band on its upper half, a lip of 3 px
--     plate.rim, .face, .band, .lip    plate:SetTone(name) (of TONES; blue for a name that is not there)
--     plate:SetRim(name)           the rim in a colour of COLORS (the chosen one of a group); nil: ink
--     plate:SetShown(on)
--   Look.Panel(host [, kind]) -> panel
--                                  the ground of a window over the whole of host: an ink edge of 2 px
--                                  and the ground of its kind: "window" (night, the default), "card"
--                                  (navy), "input" (the dark inside of a box), "band" (slate)
--     panel.edge, .ground          panel:SetEdge(name) (a colour of COLORS; nil: ink)   panel:SetShown(on)
--   Look.WindowRim(host [, accent]) -> rim
--                                  a single inset outline for a window, with two slanted corners
--     rim:SetLit(on)               use the optional RGB accent or the light steel tint
--     rim:SetShown(on)             hide or show the outline alone
--   Since version 3:
--   Look.Font(base, kind [, step | { height = n } [, name]]) -> font object or nil
--                                  a derived font: the face of base (a font object or its global
--                                  name; nil: GameFontHighlight) with the flags of kind: "base" (the
--                                  flags and the shadow of base), "none" (no outline, the shadow of
--                                  base), "outline", "heavy" (thick), "number" (outline; the yellow
--                                  is put on the string by Look.Text); nil or another word: "outline".
--                                  The outlined kinds carry no shadow. step: points added to the
--                                  size base has now (the sum at least 6); { height = n }: a size of
--                                  the caller's layout (rounded, 6..64): the face follows base, the
--                                  size does not. Made once per base, kind and step or height as a
--                                  font object without a global name (no new global); a derived font
--                                  given as base stands for its own base. name: for a game call that
--                                  wants a font by its name (a cooldown's countdown), the caller's
--                                  own global name (declared by the caller): one font of that name,
--                                  made again when the call asks for another base, kind or size.
--                                  nil without CreateFont, for a base that is not a named font
--                                  object or has no face yet, and once Look.FONT_LIMIT fonts are
--                                  made: the caller keeps its own way.
--   Look.FontBase(font) -> name    the game font a derived font is made from; nil for any other
--   Look.Refont([base])            makes every derived font (or those of one base) again from the
--                                  face and size its base has now; raises Look.fontRev by one.
--                                  Called by the font addon of the family after it changed the
--                                  game's font objects; anyone may call it after changing a base.
--   Look.fontRev                   a number raised by every Refont (a cache of a text style keys on it)
--   Look.FONT_LIMIT                the most derived fonts (256)
--
-- Rules:
-- * Nothing here runs by itself: no event, no update script, no timer. The file keeps no saved
--   data and no list of what it made, but one: a bounded table of the derived font objects (one
--   per base, kind and step or height; never frames or strings), read only by Look.Refont.
-- * Every texture made here belongs to the frame it was asked for and never takes the mouse.
-- * A newer version adds; it never renames or takes away.
local ADDON_NAME, ns = ...
local LIB_VERSION = 14

local _bzExisting = rawget(_G, "BayzUILook")
if type(_bzExisting) == "table" then
    if type(ns) == "table" then ns.BzLook = _bzExisting end
    if type(_bzExisting.hosts) ~= "table" then _bzExisting.hosts = {} end
    if type(ADDON_NAME) == "string" then _bzExisting.hosts[ADDON_NAME] = LIB_VERSION end
    if (tonumber(_bzExisting.version) or 0) >= LIB_VERSION then return end
end
local _bzFn, _bzErr = loadstring([====[
local LIB_VERSION, ADDON_NAME, ns = ...
local type, tonumber, tostring, setmetatable, rawget, pcall, ipairs, pairs, select =
    type, tonumber, tostring, setmetatable, rawget, pcall, ipairs, pairs, select
local floor, max, min = math.floor, math.max, math.min

local lib = rawget(_G, "BayzUILook")
if type(lib) ~= "table" then
    lib = {}
    _G.BayzUILook = lib
end
if type(ns) == "table" then ns.BzLook = lib end
if type(lib.hosts) ~= "table" then lib.hosts = {} end
if type(ADDON_NAME) == "string" then lib.hosts[ADDON_NAME] = LIB_VERSION end
if (tonumber(lib.version) or 0) >= LIB_VERSION then return end
lib.version = LIB_VERSION
lib.owner = type(ADDON_NAME) == "string" and ADDON_NAME or nil

-----------------------------------------------------------------------------
-- Art and colours
-----------------------------------------------------------------------------
local PLAIN = "Interface\\Buttons\\WHITE8X8"
local ART = "Interface\\AddOns\\" .. (lib.owner or "BayzUI-UnitFrames") .. "\\Libs\\BayzUILook\\Media\\"
lib.PLAIN, lib.ART = PLAIN, ART
lib.FILL = ART .. "fill"
local SLASH, BADGE = ART .. "slash", ART .. "badge"

-- Transparent action artwork. The load owner carries a complete set so each
-- addon can run alone. Never rewrite button titles, commands or click scripts.
local controls = {}
local names = "settings close lock unlock fold expand search clear left right up down refresh reset move resize "
    .. "add minus check filter history delete copy save help pin"
for key in names:gmatch("%S+") do
    controls[key] = ART .. "control-" .. key
end
controls.next, controls.back, controls.plus = controls.right, controls.left, controls.add
function lib.ControlTexture(key) return controls[key] end

function lib.ControlState(button, down)
    local art = button.bzControlArt
    if not art then return end
    local off = button.IsEnabled and button:IsEnabled() == false
    local k = off and .65 or down and .77 or 1
    art:SetVertexColor(k, k, k, off and .65 or 1)
    if art.SetDesaturated then art:SetDesaturated(off or false) end
end

local function placeControl(button)
    local art = button.bzControlArt
    if not art then return end
    local label = button.bzControlText
    local height = tonumber(button:GetHeight()) or 0
    local size = button.bzControlSize
    if height > 0 then size = min(size, max(8, height - 4)) end
    art:ClearAllPoints()
    if button.bzControlOnly then
        art:SetPoint("CENTER", button, "CENTER", 0, 0)
        if label and label.SetAlpha then label:SetAlpha(0) end
    else
        local getWidth = label and (label.GetUnboundedStringWidth or label.GetStringWidth)
        local text = getWidth and getWidth(label)
        local width = tonumber(button:GetWidth()) or 0
        -- FontStrings anchored by their centre alone measure their ink, not
        -- the button. A split action supplies its smaller caption rectangle.
        local available = button.bzControlSpace
        if type(available) == "number" and available > 0 then width = min(width, available) end
        -- Keep the centered label exactly where the control put it. Recheck
        -- the free margin on show, including after font or locale changes.
        if type(text) ~= "number" or text <= 0 or width - text < 2 * (size + 5)
            or (label.IsTruncated and label:IsTruncated()) then art:Hide(); return end
        art:SetPoint("RIGHT", label, "CENTER", -floor(text * .5 + .5) - 4, 0)
    end
    art:SetSize(size, size)
    lib.ControlState(button)
    art:Show()
end

function lib.ControlIcon(button, action, size, label, only)
    local path = controls[action]
    if not path or not button or not button.CreateTexture then return end
    if type(label) ~= "table" and type(label) ~= "userdata" then label = nil end
    local art = button.bzControlArt
    if not art then
        art = button:CreateTexture(nil, "OVERLAY", nil, 6)
        if not art or not art.SetTexture or not art.SetSize then return end
        button.bzControlArt = art
    end
    if button.bzControlOnly and button.bzControlText and (not only or label ~= button.bzControlText) then
        button.bzControlText:SetAlpha(button.bzControlAlpha or 1)
    end
    if only and label and (not button.bzControlOnly or label ~= button.bzControlText) then
        button.bzControlAlpha = label.GetAlpha and label:GetAlpha() or 1
    end
    if button.bzControlKey ~= action then art:SetTexture(path) end
    button.bzControlKey, button.bzControlSize = action, tonumber(size) or 16
    button.bzControlText, button.bzControlOnly = label, only or not label
    placeControl(button)
    return art
end

local function hex(code)
    local function part(at) return tonumber(code:sub(at, at + 1), 16) / 255 end
    return { part(1), part(3), part(5) }
end

local COLORS = {
    ink = hex("0B0F14"), night = hex("12181F"), navy = hex("1D2831"), slate = hex("24323D"), line = hex("344C5B"),
    white = hex("FFFFFF"), yellow = hex("FFD83A"),
    blue = hex("4BC8E8"), orange = hex("E5B04A"), purple = hex("B592E6"), cyan = hex("4BC8E8"), teal = hex("60CEA3"),
    green = hex("56C896"), red = hex("E0635C"), pink = hex("EA837E"), gray = hex("7B8C99"),
}
local TONES = {
    blue = { hex("202C36"), hex("385161"), hex("162028") },
    orange = { hex("362A18"), hex("E5B04A"), hex("241C10") },
    purple = { hex("272038"), hex("B592E6"), hex("1B1628") },
    green = { hex("1C362A"), hex("56C896"), hex("13261D") },
    red = { hex("3A1C1E"), hex("E0635C"), hex("281314") },
    gray = { hex("1B252E"), hex("344C5B"), hex("131B22") },
}
local INK = COLORS.ink
lib.COLORS, lib.TONES, lib.INK = COLORS, TONES, INK

function lib.Color(name)
    local color = COLORS[name] or COLORS.white
    return color[1], color[2], color[3]
end

-- the colour of a tone or of a colour name (grey pictures carry the bands themselves)
local function faceOf(name)
    local tone = TONES[name]
    local color = tone and tone[1] or COLORS[name] or COLORS.white
    return color[1], color[2], color[3]
end

-----------------------------------------------------------------------------
-- Bars and text
-----------------------------------------------------------------------------
function lib.Fill(bar)
    bar:SetStatusBarTexture(lib.FILL)
end

-----------------------------------------------------------------------------
-- Derived fonts: our strings take a font object made from a game font object
-----------------------------------------------------------------------------
local FONT_LIMIT = 256
local KIND_FLAGS = { none = "", outline = "OUTLINE", heavy = "THICKOUTLINE", number = "OUTLINE" }
local KEEPS_SHADOW = { base = true, none = true }
lib.FONT_LIMIT = FONT_LIMIT
if type(lib.fontRev) ~= "number" then lib.fontRev = 0 end
-- one table for every copy: fonts[key] = { font, base, kind, step, height }, order[i] = key, byFont[font] = key
if type(lib.derived) ~= "table" then lib.derived = { fonts = {}, order = {} } end
local derived = lib.derived
if type(derived.byFont) ~= "table" then derived.byFont = {} end

local function plainNumber(value)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

local function call(object, method, ...)
    local fn = object and object[method]
    if type(fn) ~= "function" then return false end
    return pcall(fn, object, ...)
end

local function nameOf(object)
    if type(object) == "string" then return object end
    if type(object) ~= "table" then return nil end
    local ok, name = call(object, "GetName")
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- the name of the game's font object a base stands for (a derived font stands for its own base)
local function baseName(base)
    if base == nil then base = "GameFontHighlight" end
    local key = type(base) == "table" and derived.byFont[base]
    local entry = key and derived.fonts[key]
    if entry then return entry.base end
    local name = nameOf(base)
    if not name then return nil end
    entry = derived.fonts[name]
    if entry then return entry.base end
    return name
end

-- the face, size and flags a font object has now; nil for anything that is not plain
local function fontOf(object)
    if type(object) ~= "table" then return nil end
    local ok, face, size, flags = call(object, "GetFont")
    if not ok or type(face) ~= "string" or face == "" then return nil end
    size = plainNumber(size)
    if not size or size <= 0 then return nil end
    if type(flags) ~= "string" then flags = "" end
    return face, size, flags
end

-- the entry's font made again from its base now; false when the base has no face
local function remake(entry)
    local base = rawget(_G, entry.base)
    local face, size, flags = fontOf(base)
    if not face then return false end
    local font = entry.font
    call(font, "CopyFontObject", base)
    local wanted = entry.height or max(6, size + entry.step)
    local kindFlags = KIND_FLAGS[entry.kind]
    if kindFlags == nil then kindFlags = flags end
    if not call(font, "SetFont", face, wanted, kindFlags) then return false end
    if not KEEPS_SHADOW[entry.kind] then call(font, "SetShadowOffset", 0, 0) end
    return true
end

local function stepText(step)
    local text = tostring(step):gsub("%-", "m"):gsub("%.", "p")
    return text
end

function lib.FontBase(font)
    local key = type(font) == "table" and derived.byFont[font]
    local entry = key and derived.fonts[key]
    return entry and entry.base or nil
end

local function newFont(own)
    local font = own and rawget(_G, own)
    if type(font) == "table" and type(font.SetFont) == "function" then return font end
    local ok, made
    if own then ok, made = pcall(CreateFont, own) else ok, made = pcall(CreateFont) end
    if not ok or type(made) ~= "table" then return nil end
    return made
end

function lib.Font(base, kind, size, own)
    if type(rawget(_G, "CreateFont")) ~= "function" then return nil end
    if type(own) ~= "string" or own == "" then own = nil end
    local name = baseName(base)
    if not name then return nil end
    if kind ~= "base" and kind ~= "none" and kind ~= "heavy" and kind ~= "number" then kind = "outline" end
    local step, height = 0, nil
    if type(size) == "table" then
        height = plainNumber(size.height)
        if not height then return nil end
        height = min(64, max(6, floor(height + 0.5)))
    elseif plainNumber(size) then
        step = floor(size * 100 + 0.5) / 100
    end
    local key = own and ("=" .. own) or (name .. "_" .. kind .. "_" .. (height and ("h" .. height) or stepText(step)))
    local entry = derived.fonts[key]
    if entry and entry.base == name and entry.kind == kind and entry.step == step and entry.height == height then
        return entry.font
    end
    if not fontOf(rawget(_G, name)) then return nil end
    if entry then
        -- the caller's named font asked for another look: made again in place
        entry.base, entry.kind, entry.step, entry.height = name, kind, step, height
        if not remake(entry) then return nil end
        return entry.font
    end
    if #derived.order >= FONT_LIMIT then return nil end
    local font = newFont(own)
    if not font then return nil end
    entry = { font = font, base = name, kind = kind, step = step, height = height }
    if not remake(entry) then return nil end
    derived.fonts[key] = entry
    derived.order[#derived.order + 1] = key
    derived.byFont[font] = key
    return font
end

if type(lib._refontListeners) ~= "table" then lib._refontListeners = {} end
function lib.OnRefont(owner, fn)
    if owner == nil then return end
    lib._refontListeners[owner] = type(fn) == "function" and fn or nil
end

function lib.Refont(base)
    local only = base ~= nil and baseName(base) or nil
    if base == nil or only then
        for _, key in ipairs(derived.order) do
            local entry = derived.fonts[key]
            if entry and (not only or entry.base == only) then remake(entry) end
        end
    end
    lib.fontRev = (tonumber(lib.fontRev) or 0) + 1
    local listeners = lib._refontListeners
    if type(listeners) == "table" then
        local keys, n = {}, 0
        for owner in pairs(listeners) do n = n + 1; keys[n] = owner end
        for i = 1, n do
            local fn = listeners[keys[i]]
            if type(fn) == "function" then pcall(fn, lib.fontRev, base) end
        end
    end
    return lib.fontRev
end

-- what a string shows besides its font, given back after it took a font object
local function keepLook(fontString)
    local kept = {}
    local ok, a, b, c, d = call(fontString, "GetTextColor")
    if ok and plainNumber(a) and plainNumber(b) and plainNumber(c) then
        kept.color = { a, b, c, plainNumber(d) or 1 }
    end
    ok, a = call(fontString, "GetJustifyH")
    if ok and type(a) == "string" then kept.h = a end
    ok, a = call(fontString, "GetJustifyV")
    if ok and type(a) == "string" then kept.v = a end
    ok, a = call(fontString, "GetSpacing")
    if ok and plainNumber(a) then kept.spacing = a end
    return kept
end

local function giveBack(fontString, kept)
    if kept.color then call(fontString, "SetTextColor", kept.color[1], kept.color[2], kept.color[3], kept.color[4]) end
    if kept.h then call(fontString, "SetJustifyH", kept.h) end
    if kept.v then call(fontString, "SetJustifyV", kept.v) end
    if kept.spacing then call(fontString, "SetSpacing", kept.spacing) end
end

function lib.Text(fontString, kind, size)
    local font
    local ok, object = call(fontString, "GetFontObject")
    if ok and type(object) == "table" then font = lib.Font(object, kind or "outline", size) end
    if font then
        local kept = keepLook(fontString)
        fontString:SetFontObject(font)
        giveBack(fontString, kept)
    else
        -- version 2: the face pinned on the string
        local path, height = fontString:GetFont()
        if path and plainNumber(height) then
            if type(size) == "table" and plainNumber(size.height) then
                height = min(64, max(6, floor(size.height + 0.5)))
            elseif plainNumber(size) then
                height = max(6, height + size)
            end
            local flags = KIND_FLAGS[kind or "outline"] or "OUTLINE"
            if kind == "base" then flags = select(3, fontString:GetFont()) or "" end
            fontString:SetFont(path, height, flags)
        end
    end
    if not KEEPS_SHADOW[kind] then fontString:SetShadowOffset(0, 0) end
    if kind == "number" then fontString:SetTextColor(COLORS.yellow[1], COLORS.yellow[2], COLORS.yellow[3]) end
end

-----------------------------------------------------------------------------
-- Segments: slanted cuts over a bar
-----------------------------------------------------------------------------
local Cuts = {}
Cuts.__index = Cuts

function Cuts:Place(width, height)
    if type(width) ~= "number" or type(height) ~= "number" then return end
    if width == self.width and height == self.height then return end
    self.width, self.height = width, height
    local count, bar = self.count, self.bar
    local slash = max(5, floor(height * 0.8 + 0.5))        -- the picture's width: the line leans by about half of it
    for i = 1, count - 1 do
        local cut = self[i]
        cut:ClearAllPoints()
        cut:SetSize(slash, height)
        cut:SetPoint("CENTER", bar, "LEFT", floor(i * width / count + 0.5), 0)
    end
end

function Cuts:SetShown(on)
    for i = 1, self.count - 1 do self[i]:SetShown(on and true or false) end
end

function lib.Segments(bar, count, layer, sub)
    count = max(2, floor(tonumber(count) or 10))
    local cuts = setmetatable({ bar = bar, count = count }, Cuts)
    for i = 1, count - 1 do
        local cut = bar:CreateTexture(nil, layer or "ARTWORK", nil, sub or 2)
        cut:SetTexture(SLASH)
        cut:SetVertexColor(INK[1], INK[2], INK[3], 1)
        cuts[i] = cut
    end
    return cuts
end

-----------------------------------------------------------------------------
-- Badge: a slanted plate with an ink rim
-----------------------------------------------------------------------------
local Badge = {}
Badge.__index = Badge
local RIM = 1

function Badge:SetSize(width, height)
    self.face:SetSize(width, height)
    -- (the rim is the same shape, larger: the slanted sides get the same line as the level ones)
    self.rim:SetSize(width + RIM * 2 + 1, height + RIM * 2)
end

function Badge:SetPoint(point, relativeTo, relativePoint, x, y)
    self.face:ClearAllPoints()
    self.face:SetPoint(point, relativeTo, relativePoint, x or 0, y or 0)
end

function Badge:SetTone(name)
    self.face:SetVertexColor(faceOf(name))
end

function Badge:SetShown(on)
    on = on and true or false
    self.face:SetShown(on)
    self.rim:SetShown(on)
end

function lib.Badge(host, tone, layer)
    layer = layer or "ARTWORK"
    local rim = host:CreateTexture(nil, layer, nil, 5)
    rim:SetTexture(BADGE)
    rim:SetVertexColor(INK[1], INK[2], INK[3], 1)
    local face = host:CreateTexture(nil, layer, nil, 6)
    face:SetTexture(BADGE)
    rim:SetPoint("CENTER", face, "CENTER", 0, 0)
    local badge = setmetatable({ face = face, rim = rim }, Badge)
    badge:SetTone(tone or "purple")
    return badge
end

-----------------------------------------------------------------------------
-- Plate: the face of a button. Panel: the ground of a window.
-----------------------------------------------------------------------------
local DEEP = hex("0C1116")                      -- the inside of a box
local GROUNDS = { window = COLORS.night, card = COLORS.navy, input = DEEP, band = COLORS.slate }
local LIP = 1

local function paint(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], 1)
end

-- Flat look keeps arcade end-cap slots hidden while preserving the API table.
local ARCADE = ART .. "arcade"
local function slice(host, layer, depth, x, y, w, h)
    local t = host:CreateTexture(nil, layer, nil, depth)
    t:SetTexture(ARCADE)
    t:SetTexCoord(x / 64, (x + w) / 64, y / 64, (y + h) / 64)
    return t
end

local Arcade = {}
Arcade.__index = Arcade

function Arcade:SetShown()
    self.left:Hide()
    self.center:Hide()
    self.right:Hide()
end

function lib.ArcadeFace(host, anchor)
    anchor = anchor or host
    if anchor.bzArcadeCap then return anchor.bzArcadeCap end
    local left = slice(host, "BORDER", 6, 0, 0, 6, 24)
    local right = slice(host, "BORDER", 6, 18, 0, 6, 24)
    local center = slice(host, "BORDER", 6, 11, 0, 2, 24)
    left:Hide()
    center:Hide()
    right:Hide()
    local cap = setmetatable({ left = left, center = center, right = right }, Arcade)
    anchor.bzArcadeCap = cap
    return cap
end


local Plate = {}
Plate.__index = Plate

function Plate:SetTone(name)
    local tone = TONES[name] or TONES.blue
    if tone == self.tone and not self.accentOn then return end
    self.tone, self.accentOn = tone, nil
    paint(self.face, tone[1])
    paint(self.band, tone[2])
    paint(self.lip, tone[3])
    if self.customRim == nil then
        self.edge = tone[2]
        paint(self.rim, tone[2])
    end
end

function Plate:SetRim(name)
    self.customRim = name
    local color = type(name) == "table" and name
        or (name ~= nil and COLORS[name])
        or (self.accentOn and self.accentRim)
        or (self.tone and self.tone[2])
        or COLORS.line
    if color == self.edge then return end
    self.edge = color
    paint(self.rim, color)
end

function Plate:SetAccent(c, on)
    if type(c) ~= "table" or not on then
        self.accentOn, self.accentRim = nil, nil
        if self.tone then paint(self.face, self.tone[1]) end
        self.edge = nil
        self:SetRim(self.customRim)
        return
    end
    self.accentOn, self.accentRim = true, c
    self.face:SetColorTexture(.10 + c[1] * .16, .14 + c[2] * .16, .18 + c[3] * .16, 1)
    if self.customRim == nil then
        self.edge = c
        paint(self.rim, c)
    end
end

function Plate:SetShown(on)
    on = on and true or false
    self.rim:SetShown(on)
    self.face:SetShown(on)
    self.band:Hide()
    self.lip:Hide()
    self.light:Hide()
    self.cap:SetShown(false)
end

function lib.Plate(host, tone)
    local rim = host:CreateTexture(nil, "BACKGROUND")
    rim:SetAllPoints(host)
    local face = host:CreateTexture(nil, "BORDER")
    face:SetPoint("TOPLEFT", host, "TOPLEFT", RIM, -RIM)
    face:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -RIM, RIM)
    local band = host:CreateTexture(nil, "BORDER", nil, 1)
    band:Hide()
    local lip = host:CreateTexture(nil, "BORDER", nil, 1)
    lip:SetHeight(LIP)
    lip:Hide()
    local light = host:CreateTexture(nil, "BORDER", nil, 2)
    light:Hide()
    local plate = setmetatable({ rim = rim, face = face, band = band, lip = lip, light = light }, Plate)
    plate.cap = lib.ArcadeFace(host)
    plate:SetTone(tone or "blue")
    plate:SetRim(nil)
    return plate
end

-- Use the same drag driver as other movable windows. Keep the user's chosen
-- size separate from a temporary fit to a smaller screen or a larger roster.
function lib.WindowSize(host, pad, wanted, save)
    local w, h = host:GetWidth(), host:GetHeight()
    if not w or not h or w < 1 or h < 1 then return end
    local function fit(value)
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        if sw < 16 or sh < 16 then return end
        local factor = min(1.5, max(.5, tonumber(value) or 1))
        factor = min(factor, sw / (host:GetWidth() + 8), sh / (host:GetHeight() + 8))
        if math.abs(factor - host:GetScale()) > .0001 then host:SetScale(factor) end
        return factor
    end
    fit(wanted)
    if host.bzWindowGrip or not pad or not pad.AttachResize then return end
    local grip = pad.AttachResize(host, host, {
        min = .5, max = 1.5, step = .01, wheel = false,
        get = function() return host:GetScale() end,
        set = function(value)
            local applied = fit(value)
            if applied then save(applied) end
        end,
    })
    if not grip then return end
    host.bzWindowGrip = grip
    local mark = grip:GetRegions()
    if mark and mark.SetAlpha then mark:SetAlpha(0) end
    grip:ClearAllPoints()
    grip:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 3, -3)
    grip:SetSize(24, 24)
    grip:SetFrameLevel(host:GetFrameLevel() + 18)
    lib.Plate(grip, "gray")
    lib.ControlIcon(grip, "resize", 18, nil, true)
end


local Panel = {}
Panel.__index = Panel

function Panel:SetEdge(name)
    local color = type(name) == "table" and name or (name ~= nil and COLORS[name]) or COLORS.line
    if color == self.color then return end
    self.color = color
    paint(self.edge, color)
end

function Panel:SetShown(on)
    on = on and true or false
    self.edge:SetShown(on)
    self.ground:SetShown(on)
    self.inset:Hide()
end

function lib.Panel(host, kind)
    local edge = host:CreateTexture(nil, "BACKGROUND", nil, -8)
    edge:SetAllPoints(host)
    local ground = host:CreateTexture(nil, "BACKGROUND", nil, -7)
    ground:SetPoint("TOPLEFT", host, "TOPLEFT", RIM, -RIM)
    ground:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -RIM, RIM)
    paint(ground, GROUNDS[kind] or GROUNDS.window)
    local inset = host:CreateTexture(nil, "BACKGROUND", nil, -6)
    inset:Hide()
    local panel = setmetatable({ edge = edge, ground = ground, inset = inset }, Panel)
    panel:SetEdge("line")
    return panel
end

-----------------------------------------------------------------------------
-- Crisp 1px outer perimeter border tinted with the addon's accent colour.
local Rim = {}
Rim.__index = Rim
local STEEL, LIT = hex("344C5B"), hex("5C7D94")

function Rim:SetLit(on)
    on = not not on
    if self.lit == on then return end
    self.lit = on
    local c = self.accent
    local r, g, b
    if self.hasAccent then
        local k = on and 1 or .78
        r = STEEL[1] * (1 - k) + c[1] * k
        g = STEEL[2] * (1 - k) + c[2] * k
        b = STEEL[3] * (1 - k) + c[3] * k
    else
        local base = on and LIT or STEEL
        r, g, b = base[1], base[2], base[3]
    end
    for _, t in ipairs(self.line) do t:SetVertexColor(r, g, b, .95) end
end

function Rim:SetShown(on)
    on = not not on
    if self.shown == on then return end
    self.shown = on
    for _, t in ipairs(self.parts) do t:SetShown(on) end
end

-----------------------------------------------------------------------------
-- Shared BayzUI Window Focus (MRU Z-order) & Off-Screen Drag Manager.
-- Unifies top-level movable BayzUI windows on HIGH strata, brings the most
-- recently clicked/shown/dragged window cleanly to the front, and disables
-- screen-edge clamping so windows can be dragged partially off-screen.
-----------------------------------------------------------------------------
do
    local wm = rawget(_G, "BayzUI_WindowManager")
    if type(wm) ~= "table" then
        wm = {}
        _G.BayzUI_WindowManager = wm
    end
    wm.order = type(wm.order) == "table" and wm.order or {}
    wm.set = type(wm.set) == "table" and wm.set or {}
    wm.hooked = type(wm.hooked) == "table" and wm.hooked or {}
    wm.version = LIB_VERSION

    local ALLOWED_STRATA = { MEDIUM = true, HIGH = true, DIALOG = true }

    local function isSecretVal(v)
        local fn = rawget(_G, "issecretvalue")
        if type(fn) == "function" then
            local ok, res = pcall(fn, v)
            if ok and res then return true end
        end
        return false
    end

    local function canTouch(frame)
        if type(frame) ~= "table" then return false end
        local ic = rawget(_G, "InCombatLockdown")
        if type(ic) == "function" and ic() then
            if type(frame.IsProtected) == "function" then
                local ok, prot = pcall(frame.IsProtected, frame)
                if not ok or prot then return false end
            end
        end
        return true
    end

    local function isEligible(frame, opts)
        if type(frame) ~= "table" or not frame.SetFrameStrata then return false end
        if frame.bzNoWindowFocus then return false end
        if opts and opts.force then return true end
        local uiParent = rawget(_G, "UIParent")
        if uiParent and type(frame.GetParent) == "function" then
            local ok, par = pcall(frame.GetParent, frame)
            if not ok or par ~= uiParent then return false end
        end
        if type(frame.IsMovable) == "function" then
            local ok, mov = pcall(frame.IsMovable, frame)
            if not ok or not mov then return false end
        else
            return false
        end
        if type(frame.GetFrameStrata) == "function" then
            local ok, st = pcall(frame.GetFrameStrata, frame)
            if ok and type(st) == "string" and not ALLOWED_STRATA[st] then
                return false
            end
        end
        local w = type(frame.GetWidth) == "function" and tonumber((select(2, pcall(frame.GetWidth, frame)))) or 0
        local h = type(frame.GetHeight) == "function" and tonumber((select(2, pcall(frame.GetHeight, frame)))) or 0
        if (w > 0 and w < 180) or (h > 0 and h < 120) then return false end
        return true
    end

    local function bringToFront(frame)
        if not frame or not wm.set[frame] then return false end
        local order = wm.order
        for i = #order, 1, -1 do
            if order[i] == frame then
                table.remove(order, i)
                break
            end
        end
        order[#order + 1] = frame
        if not canTouch(frame) then return false end
        local slot = 0
        for i = 1, #order do
            local f = order[i]
            local shown = f and type(f.IsShown) == "function" and select(2, pcall(f.IsShown, f))
            if shown and canTouch(f) then
                slot = slot + 1
                pcall(f.SetFrameStrata, f, f.bzWindowStrata or "HIGH")
                if type(f.SetFrameLevel) == "function" then
                    pcall(f.SetFrameLevel, f, 20 + (slot - 1) * 40)
                end
            end
        end
        if type(frame.Raise) == "function" then pcall(frame.Raise, frame) end
        return true
    end

    local function findManagedAncestor(node)
        local cur, depth = node, 0
        while type(cur) == "table" and not isSecretVal(cur) and depth < 16 do
            if wm.set[cur] then return cur end
            local gp = cur.GetParent
            if type(gp) ~= "function" then break end
            local okP, par = pcall(gp, cur)
            if not okP or isSecretVal(par) or par == cur then break end
            cur = par
            depth = depth + 1
        end
        return nil
    end

    local function resolveClickedWindow()
        local fociFn = rawget(_G, "GetMouseFoci")
        if type(fociFn) == "function" then
            local ok, list = pcall(fociFn)
            if ok and type(list) == "table" and not isSecretVal(list) then
                local top = list[1]
                if top ~= nil then return findManagedAncestor(top) end
                return nil
            end
        end
        local focusFn = rawget(_G, "GetMouseFocus")
        if type(focusFn) == "function" then
            local ok, cur = pcall(focusFn)
            if ok and type(cur) == "table" and not isSecretVal(cur) then
                return findManagedAncestor(cur)
            end
            return nil
        end
        local best, bestLvl = nil, -1
        for i = 1, #wm.order do
            local f = wm.order[i]
            if f and type(f.IsShown) == "function" and select(2, pcall(f.IsShown, f))
                and type(f.IsMouseOver) == "function" and select(2, pcall(f.IsMouseOver, f)) then
                local lvl = type(f.GetFrameLevel) == "function" and (tonumber(select(2, pcall(f.GetFrameLevel, f))) or 0) or i
                if lvl >= bestLvl then best, bestLvl = f, lvl end
            end
        end
        return best
    end

    local function ensureWatcher()
        if wm.watcher then return end
        local cf = rawget(_G, "CreateFrame")
        if type(cf) ~= "function" then return end
        local ok, w = pcall(cf, "Frame")
        if not ok or not w then return end
        wm.watcher = w
        w:SetScript("OnEvent", function()
            local hit = resolveClickedWindow()
            if hit then bringToFront(hit) end
        end)
        pcall(w.RegisterEvent, w, "GLOBAL_MOUSE_DOWN")
    end

    local function enroll(frame, opts)
        if not isEligible(frame, opts) then return false end
        ensureWatcher()
        if opts and type(opts.strata) == "string" then
            frame.bzWindowStrata = opts.strata
        elseif not frame.bzWindowStrata then
            frame.bzWindowStrata = "HIGH"
        end
        if opts and opts.keepClamped then frame.bzKeepClamped = true end
        if canTouch(frame) then
            pcall(frame.SetFrameStrata, frame, frame.bzWindowStrata)
            if type(frame.SetToplevel) == "function" then pcall(frame.SetToplevel, frame, true) end
            if not frame.bzKeepClamped and type(frame.SetClampedToScreen) == "function" then
                pcall(frame.SetClampedToScreen, frame, false)
            end
        end
        if not wm.set[frame] then
            wm.set[frame] = true
            wm.order[#wm.order + 1] = frame
            if type(frame.HookScript) == "function" then
                pcall(frame.HookScript, frame, "OnDragStart", function(self)
                    bringToFront(self)
                end)
            end
        end
        if type(frame.IsShown) == "function" and select(2, pcall(frame.IsShown, frame)) then
            bringToFront(frame)
        end
        return true
    end

    local function watchFrame(frame, opts)
        if type(frame) ~= "table" or frame.bzNoWindowFocus then return false end
        local enrolled = enroll(frame, opts)
        if not wm.hooked[frame] and type(frame.HookScript) == "function" then
            local uiParent = rawget(_G, "UIParent")
            local isTop = (opts and opts.force) or (not uiParent)
                or (type(frame.GetParent) == "function" and select(2, pcall(frame.GetParent, frame)) == uiParent)
            if isTop then
                wm.hooked[frame] = true
                local savedOpts = opts
                pcall(frame.HookScript, frame, "OnShow", function(self)
                    if wm.set[self] then
                        if canTouch(self) and not self.bzKeepClamped and type(self.SetClampedToScreen) == "function" then
                            pcall(self.SetClampedToScreen, self, false)
                        end
                        bringToFront(self)
                    else
                        enroll(self, savedOpts)
                    end
                end)
            end
        end
        return enrolled
    end

    wm.Register = watchFrame
    wm.BringToFront = bringToFront
    lib.ManageWindow = watchFrame
    lib.BringToFront = bringToFront
end

function lib.WindowRim(host, accent)
    if not host or not host.CreateTexture then return end
    local current = host.bzWoWWindowRim
    if current then
        if type(accent) == "table" and not current.hasAccent then
            current.accent, current.hasAccent, current.lit = accent, true, nil
            current:SetLit(false)
        end
        if lib.ManageWindow then lib.ManageWindow(host) end
        return current
    end
    local hasAccent = type(accent) == "table" and tonumber(accent[1]) ~= nil
    local rim = setmetatable({
        parts = {}, line = {}, shown = true, accent = accent or LIT, hasAccent = hasAccent,
    }, Rim)
    local function bar(a, b, horizontal)
        local t = host:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetTexture(PLAIN)
        t:SetPoint(a, host, a, 0, 0)
        t:SetPoint(b, host, b, 0, 0)
        if horizontal then t:SetHeight(1) else t:SetWidth(1) end
        rim.parts[#rim.parts + 1] = t
        rim.line[#rim.line + 1] = t
    end
    bar("TOPLEFT", "TOPRIGHT", true)
    bar("BOTTOMLEFT", "BOTTOMRIGHT", true)
    bar("TOPLEFT", "BOTTOMLEFT", false)
    bar("TOPRIGHT", "BOTTOMRIGHT", false)

    rim:SetLit(false)
    host.bzWoWWindowRim = rim
    if lib.ManageWindow then lib.ManageWindow(host) end
    return rim
end

-----------------------------------------------------------------------------
-- Uniform sub-window chrome: dark window panel, perimeter rim, 2px top
-- addon-signature accent bar, header band, live-font title and red close.
-----------------------------------------------------------------------------
local function subWindowText(value)
    if type(value) == "table" then
        local loc = rawget(_G, "GetLocale")
        local isKo = type(loc) == "function" and loc() == "koKR"
        return isKo and (value[1] or value[2] or "") or (value[2] or value[1] or "")
    end
    return type(value) == "string" and value or ""
end

local function closeSubHover(b)
    if b.bzSubClosePlate then
        b.bzSubClosePlate.face:SetColorTexture(.31, .14, .15, 1)
        b.bzSubClosePlate.rim:SetColorTexture(.95, .44, .41, 1)
    end
end
local function closeSubLeave(b)
    if b.bzSubClosePlate then
        b.bzSubClosePlate.face:SetColorTexture(TONES.red[1][1], TONES.red[1][2], TONES.red[1][3], 1)
        b.bzSubClosePlate.rim:SetColorTexture(TONES.red[2][1], TONES.red[2][2], TONES.red[2][3], 1)
    end
    if b.bzControlArt then lib.ControlState(b, false) end
end
local function closeSubDown(b)
    if b.bzSubClosePlate then
        b.bzSubClosePlate.face:SetColorTexture(TONES.red[3][1], TONES.red[3][2], TONES.red[3][3], 1)
    end
    if b.bzControlArt then lib.ControlState(b, true) end
end

function lib.SubWindow(frame, opts)
    if not frame or not frame.CreateTexture then return nil end
    opts = type(opts) == "table" and opts or {}
    local ac = type(opts.accent) == "table" and tonumber(opts.accent[1]) and opts.accent
        or (type(opts.addon) == "string" and lib.Accent(opts.addon))
        or COLORS.blue
    local headH = tonumber(opts.headerHeight) or 34
    if frame.SetClampedToScreen then frame:SetClampedToScreen(opts.clamped == true) end
    if opts.clamped == true then frame.bzKeepClamped = true end
    local sw = frame.bzSubWindow
    if not sw then
        sw = {}
        sw.panel = lib.Panel(frame, "window")
        sw.panel.ground:SetColorTexture(.071, .094, .122, .96)
        sw.rim = lib.WindowRim(frame, ac)
        local accentBar = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        accentBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        accentBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        accentBar:SetHeight(2)
        sw.accentBar = accentBar
        local headBg = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
        headBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -3)
        headBg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -3)
        headBg:SetHeight(max(1, headH - 2))
        headBg:SetColorTexture(.090, .129, .165, .98)
        sw.headBg = headBg
        local headStripe = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        headStripe:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -3)
        headStripe:SetSize(3, max(1, headH - 2))
        sw.headStripe = headStripe
        local headRule = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        headRule:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -(headH + 1))
        headRule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -(headH + 1))
        headRule:SetHeight(1)
        headRule:SetColorTexture(COLORS.line[1], COLORS.line[2], COLORS.line[3], .85)
        sw.headRule = headRule
        local cf = rawget(_G, "CreateFrame")
        if opts.movable ~= false and type(cf) == "function" then
            if frame.SetMovable then frame:SetMovable(true) end
            local header = cf("Frame", nil, frame)
            header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
            header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
            header:SetHeight(headH)
            if header.EnableMouse then header:EnableMouse(true) end
            if header.RegisterForDrag then header:RegisterForDrag("LeftButton") end
            if header.SetScript then
                header:SetScript("OnDragStart", function()
                    if lib.BringToFront then lib.BringToFront(frame) end
                    local ic = rawget(_G, "InCombatLockdown")
                    if (type(ic) ~= "function" or not ic()) and frame.StartMoving then frame:StartMoving() end
                end)
                header:SetScript("OnDragStop", function()
                    if frame.StopMovingOrSizing then frame:StopMovingOrSizing() end
                    if frame.SetUserPlaced then frame:SetUserPlaced(false) end
                end)
            end
            if lib.ManageWindow then lib.ManageWindow(frame, { keepClamped = opts.clamped == true }) end
            sw.header = header
        end
        local host = sw.header or frame
        local ic = host:CreateTexture(nil, "OVERLAY", nil, 2)
        ic:SetSize(20, 20)
        ic:SetPoint("LEFT", host, "LEFT", 10, 0)
        ic:Hide()
        sw.icon = ic
        local title = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        lib.Text(title, "outline")
        sw.title = title
        if opts.close ~= false and type(cf) == "function" then
            local close = cf("Button", nil, host)
            close:SetSize(22, 22)
            close:SetPoint("RIGHT", host, "RIGHT", -6, 0)
            if close.EnableMouse then close:EnableMouse(true) end
            close.bzSubClosePlate = lib.Plate(close, "red")
            local cLbl = close:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cLbl:SetPoint("CENTER", close, "CENTER", 0, 0)
            cLbl:SetText("X")
            cLbl:SetTextColor(1, 1, 1)
            lib.Text(cLbl, "outline")
            close.label = cLbl
            lib.ControlIcon(close, "close", 14, cLbl, true)
            close:SetScript("OnEnter", closeSubHover)
            close:SetScript("OnLeave", closeSubLeave)
            close:SetScript("OnMouseDown", closeSubDown)
            close:SetScript("OnMouseUp", closeSubLeave)
            close:SetScript("OnClick", function() frame:Hide() end)
            sw.close = close
        end
        local special = rawget(_G, "UISpecialFrames")
        local fname = frame.GetName and frame:GetName()
        if opts.esc ~= false and type(special) == "table" and type(fname) == "string" and fname ~= "" then
            local exists = false
            for i = 1, #special do
                if special[i] == fname then exists = true; break end
            end
            if not exists then special[#special + 1] = fname end
        end
        frame.bzSubWindow = sw
    end
    sw.accentBar:SetColorTexture(ac[1], ac[2], ac[3], .95)
    sw.headStripe:SetColorTexture(ac[1], ac[2], ac[3], .95)
    if sw.rim and sw.rim.accent ~= ac then
        sw.rim.accent, sw.rim.hasAccent, sw.rim.lit = ac, true, nil
        sw.rim:SetLit(false)
    end
    if opts.icon then
        sw.icon:SetTexture(opts.icon)
        sw.icon:Show()
        sw.title:ClearAllPoints()
        sw.title:SetPoint("LEFT", sw.icon, "RIGHT", 8, 0)
    else
        sw.icon:Hide()
        sw.title:ClearAllPoints()
        sw.title:SetPoint("LEFT", sw.header or frame, "LEFT", 12, 0)
    end
    sw.title:SetTextColor(.30 + ac[1] * .70, .30 + ac[2] * .70, .30 + ac[3] * .70)
    if opts.title ~= nil then sw.title:SetText(subWindowText(opts.title)) end
    if sw.close and type(opts.onClose) == "function" then
        sw.close:SetScript("OnClick", opts.onClose)
    end
    return sw
end

-----------------------------------------------------------------------------
-- Floating screen launchers. The art already includes a rounded rim.
-- Slots are only defaults. A player's saved free position takes priority.
-----------------------------------------------------------------------------
local iconSize, stride = 36, 42
local anchorNames = { TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true,
    RIGHT=true, BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true }

local function coord(x)
    if issecretvalue and issecretvalue(x) then return end
    return type(x)=="number" and x==x and x>-100000 and x<100000
end

local function placeLauncher(self, x, y)
    if self.dragging then return end
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    w, h = coord(w) and w or 1024, coord(h) and h or 768
    self:ClearAllPoints()
    if type(x)=="table" then
        local pos = x
        if anchorNames[pos[1]] and anchorNames[pos[2]] and coord(pos[3]) and coord(pos[4]) then
            if pos[1]~="CENTER" or pos[2]~="BOTTOMLEFT" then
                self:SetPoint(pos[1],UIParent,pos[2],pos[3],pos[4])
                return
            end
            x,y=pos[3],pos[4]
        end
    end
    if coord(x) and coord(y) then
        local half = iconSize/2
        x,y=max(half,min(w-half,x)),max(half,min(h-half,y))
        self:SetPoint("CENTER",UIParent,"BOTTOMLEFT",x,y)
    else
        local first = max(12,min(200,h-7*stride-iconSize-24))
        local perColumn = max(1,floor((h-first-8)/stride))
        local index = self.launcherSlot - 1
        self:SetPoint("TOPLEFT",UIParent,"TOPLEFT",40+floor(index/perColumn)*stride,-first-index%perColumn*stride)
    end
end

-- Only inspect other launchers on a completed drag. Never move neighbours.
local launchers = lib.launchers or setmetatable({}, {__mode="k"})
lib.launchers = launchers
local function magneticPosition(self,x,y)
    if IsShiftKeyDown and IsShiftKeyDown() then return x,y end
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if not coord(w) or not coord(h) then return x,y end
    local half,step=iconSize/2,iconSize+4
    x,y=max(half,min(w-half,x)),max(half,min(h-half,y))
    local abs=math.abs
    local points={}
    local touching=false
    for other in pairs(launchers) do
        if other~=self and not other.dragging and other:IsShown()
            and (not other.IsVisible or other:IsVisible()) then
            local a,b=other:GetCenter()
            if coord(a) and coord(b) then
                points[#points+1]={a,b}
                local dx,dy=abs(a-x),abs(b-y)
                if (dx<step and dy<step) or (dx<=iconSize+12 and dy<=12)
                    or (dy<=iconSize+12 and dx<=12) then touching=true end
            end
        end
    end
    if not touching then return x,y end
    local best,bx,by
    local function consider(a,b)
        if a<half or b<half or a>w-half or b>h-half then return end
        local d=(a-x)^2+(b-y)^2
        if best and (d>best or d==best and (a<bx or a==bx and b<=by)) then return end
        for _,p in ipairs(points) do
            if abs(a-p[1])<step-.001 and abs(b-p[2])<step-.001 then return end
        end
        best,bx,by=d,a,b
    end
    for _,p in ipairs(points) do
        consider(p[1]+step,p[2])
        consider(p[1]-step,p[2])
        consider(p[1],p[2]+step)
        consider(p[1],p[2]-step)
    end
    return bx or x,by or y
end

local function startLauncher(self)
    if self.dragging then return end
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    self.launcherOrigin={self:GetPoint(1)}
    self.dragging, self.moving = true, true
    self:StartMoving()
end

local function stopLauncher(self,cancel)
    if not self.dragging then return end
    local origin=self.launcherOrigin
    self.launcherOrigin=nil
    self:StopMovingOrSizing()
    if self.SetUserPlaced then self:SetUserPlaced(false) end
    self.dragging, self.moving = false, false
    local x,y=self:GetCenter()
    if cancel==true or not self:IsShown() or not coord(x) or not coord(y) then
        if origin and origin[1] then
            self:ClearAllPoints()
            self:SetPoint(origin[1],origin[2],origin[3],origin[4],origin[5])
        end
    else
        x,y=floor(x+.5),floor(y+.5)
        x,y=magneticPosition(self,x,y)
        self:PlaceLauncher(x,y)
        local _,_,_,dx,dy=self:GetPoint(1)
        if coord(dx) and coord(dy) then self.saveLauncher(dx,dy) end
    end
end

function lib.Launcher(name,slot,texture,save)
    local b=CreateFrame("Button",name,UIParent)
    b:SetSize(iconSize,iconSize)
    b:SetScale(1)
    b:SetFrameStrata("MEDIUM")
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:EnableMouse(true)
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local icon=b:CreateTexture(nil,"ARTWORK")
    icon:SetTexture(texture)
    icon:SetAllPoints(b)
    local light=b:CreateTexture(nil,"HIGHLIGHT")
    light:SetTexture(texture)
    light:SetAllPoints(b)
    light:SetBlendMode("ADD")
    light:SetAlpha(.35)
    b.icon, b.art = icon, icon
    b.launcherSlot, b.saveLauncher, b.PlaceLauncher = slot,save,placeLauncher
    launchers[b]=true
    b:SetScript("OnDragStart",startLauncher)
    b:SetScript("OnDragStop",stopLauncher)
    b:SetScript("OnHide",function(self)
        stopLauncher(self,true)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:PlaceLauncher()
    return b
end

-----------------------------------------------------------------------------
-- AddOns settings entry. Clients without the new art can still use the
-- original controls. Keep the addon callbacks, localization and key routing.
-----------------------------------------------------------------------------

-- Static icon colours shared by entry pages, panels and the addon-specific screens.
local accent = {
    ["BayzUI-Tooltip"] = { 163/255, 224/255, 97/255 },
    ["BayzUI-Data"] = { 212/255, 166/255, 74/255 },
    ["BayzUI-BestGear"] = { 255/255, 211/255, 95/255 },
    ["BayzUI-UnitFrames"] = { 94/255, 198/255, 105/255 },
    ["BayzUI-UtilityBar"] = { 201/255, 164/255, 239/255 },
    ["BayzUI-BuffDispel"] = { 86/255, 220/255, 179/255 },
    ["BayzUI-Quest"] = { 254/255, 209/255, 62/255 },
    ["BayzUI-FontChanger"] = { 252/255, 196/255, 101/255 },
    ["BayzUI-Translator"] = { 122/255, 218/255, 212/255 },
    ["BayzUI-Bags"] = { 211/255, 148/255, 83/255 },
    ["BayzUI-Professions"] = { 235/255, 168/255, 106/255 },
    ["BayzUI-MapFinder"] = { 75/255, 200/255, 232/255 },
    ["BayzUI-DungeonGuide"] = { 234/255, 131/255, 126/255 },
    ["BayzUI-GroupFinder"] = { 130/255, 221/255, 180/255 },
    ["BayzUI-FrameMover"] = { 134/255, 179/255, 255/255 },
    ["BayzUI-FlightMap"] = { 133/255, 185/255, 255/255 },
    ["BayzUI-Fishing"] = { 96/255, 206/255, 163/255 },
    ["BayzUI-DruidForms"] = { 245/255, 154/255, 74/255 },
    ["BayzUI-ErrorCatcher"] = { 231/255, 124/255, 112/255 },
    ["BayzUI-DevCheck"] = { 0.42, 0.85, 0.98 },
    ["BayzUI-DataDumper"] = { 0.96, 0.68, 0.34 },
}
local commandOwner = {
    ["/bzt"] = "BayzUI-Tooltip",
    ["/bzshare"] = "BayzUI-Data",
    ["/bzdata"] = "BayzUI-Data",
    ["/bzgear config"] = "BayzUI-BestGear",
    ["/bzuf"] = "BayzUI-UnitFrames",
    ["/bzub"] = "BayzUI-UtilityBar",
    ["/bzbd"] = "BayzUI-BuffDispel",
    ["/bzq"] = "BayzUI-Quest",
    ["/bzfont"] = "BayzUI-FontChanger",
    ["/bztr"] = "BayzUI-Translator",
    ["/bzb settings"] = "BayzUI-Bags",
    ["/bzpr config"] = "BayzUI-Professions",
    ["/bzmf"] = "BayzUI-MapFinder",
    ["/bzmf config"] = "BayzUI-MapFinder",
    ["/bzdg config"] = "BayzUI-DungeonGuide",
    ["/bzgf config"] = "BayzUI-GroupFinder",
    ["/bzmv"] = "BayzUI-FrameMover",
    ["/bzfl"] = "BayzUI-FlightMap",
    ["/bzfish config"] = "BayzUI-Fishing",
    ["/bzdf"] = "BayzUI-DruidForms",
    ["/bzerr settings"] = "BayzUI-ErrorCatcher",
    ["/bzdev"] = "BayzUI-DevCheck",
    ["/bzdump"] = "BayzUI-DataDumper",
}
function lib.Accent(name)
    return accent[name] or accent[commandOwner[name]]
end

local function entryFont(label, font)
    label:SetFontObject(font)
    lib.Text(label)
end
local function styleEntryButton(button)
    local p = button.entryPlate
    local label = button.entryLabel
    local off = button.IsEnabled and not button:IsEnabled()
    local down = not off and button.entryDown
    if button.bzControlArt then lib.ControlState(button, down) end
    p:SetTone(off and "gray" or "blue")
    p:SetRim(nil)
    local c = button.entryTint
    if c and not off then
        if button.entrySecondary then
            local k = down and .08 or button.entryHot and .18 or .12
            p.face:SetColorTexture(.11 + c[1] * k, .15 + c[2] * k, .19 + c[3] * k, 1)
            local rk = button.entryHot and .95 or .48
            p.rim:SetColorTexture(STEEL[1] * (1 - rk) + c[1] * rk, STEEL[2] * (1 - rk) + c[2] * rk,
                STEEL[3] * (1 - rk) + c[3] * rk, 1)
        else
            local k = down and .13 or button.entryHot and .28 or .20
            p.face:SetColorTexture(.08 + c[1] * k, .11 + c[2] * k, .14 + c[3] * k, 1)
            local rk = down and .70 or button.entryHot and 1 or .88
            p.rim:SetColorTexture(c[1] * rk, c[2] * rk, c[3] * rk, 1)
        end
    elseif not off and button.entryHot then
        p.face:SetColorTexture(.16, .22, .27, 1)
        p.rim:SetColorTexture(.36, .52, .62, 1)
    end
    label:ClearAllPoints()
    label:SetPoint("CENTER", button, "CENTER", down and 1 or 0, down and -1 or 0)
    if c and not off and not button.entrySecondary and not button.entryHot then
        label:SetTextColor(.35 + c[1] * .65, .35 + c[2] * .65, .35 + c[3] * .65, 1)
    else
        label:SetTextColor(.94, .96, .98, off and .55 or 1)
    end
end
local function enterEntry(b) b.entryHot = true; styleEntryButton(b) end
local function leaveEntry(b) b.entryHot, b.entryDown = false, false; styleEntryButton(b) end
local function downEntry(b) b.entryDown = true; styleEntryButton(b) end
local function upEntry(b) b.entryDown = false; styleEntryButton(b) end

function lib.EntryButton(button, secondary)
    local label = button.label or button.text
    if not button.entryPlate then
        button:SetSize(220, 28)
        button.entryLabel = label
        button.entrySecondary = secondary
        button.entryPlate = button.plate and button.plate.SetRim and button.plate or lib.Plate(button)
        button:SetScript("OnEnter", enterEntry)
        button:SetScript("OnLeave", leaveEntry)
        button:SetScript("OnMouseDown", downEntry)
        button:SetScript("OnMouseUp", upEntry)
        if button.HasScript and button:HasScript("OnDisable") then
            button:SetScript("OnDisable", leaveEntry)
            button:SetScript("OnEnable", leaveEntry)
        end
        label:SetWidth(208)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
    end
    entryFont(label, "GameFontHighlight")
    styleEntryButton(button)
    return label
end

local function ensureEntryCard(frame, icon, desc, hint)
    local card = frame.entryCard
    if not card then
        card = {}
        local rim = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        rim:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -5)
        rim:SetPoint("BOTTOM", hint, "BOTTOM", 0, -17)
        rim:SetWidth(558)
        card.rim = rim
        local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
        bg:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -6)
        bg:SetPoint("BOTTOM", hint, "BOTTOM", 0, -16)
        bg:SetWidth(556)
        bg:SetColorTexture(.071, .094, .122, .94)
        card.bg = bg
        local topBar = frame:CreateTexture(nil, "BORDER", nil, 1)
        topBar:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
        topBar:SetPoint("TOPRIGHT", bg, "TOPRIGHT", 0, 0)
        topBar:SetHeight(2)
        card.topBar = topBar
        local iconRim = frame:CreateTexture(nil, "BORDER", nil, -2)
        iconRim:SetPoint("CENTER", icon, "CENTER", 0, 0)
        iconRim:SetSize(38, 38)
        card.iconRim = iconRim
        local iconBg = frame:CreateTexture(nil, "BORDER", nil, -1)
        iconBg:SetPoint("CENTER", icon, "CENTER", 0, 0)
        iconBg:SetSize(36, 36)
        iconBg:SetColorTexture(.047, .067, .086, .98)
        card.iconBg = iconBg
        local divider = frame:CreateTexture(nil, "BORDER", nil, 0)
        divider:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -9)
        divider:SetSize(520, 1)
        divider:SetColorTexture(COLORS.line[1], COLORS.line[2], COLORS.line[3], .50)
        card.divider = divider
        local hintPill = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
        hintPill:SetPoint("TOPLEFT", hint, "TOPLEFT", -8, 5)
        hintPill:SetPoint("BOTTOMRIGHT", hint, "BOTTOMRIGHT", 8, -5)
        hintPill:SetColorTexture(.047, .067, .086, .72)
        card.hintPill = hintPill
        local hintBar = frame:CreateTexture(nil, "BORDER", nil, 0)
        hintBar:SetPoint("TOPLEFT", hintPill, "TOPLEFT", 0, 0)
        hintBar:SetPoint("BOTTOMLEFT", hintPill, "BOTTOMLEFT", 0, 0)
        hintBar:SetWidth(2)
        card.hintBar = hintBar
        frame.entryCard = card
    end
    return card
end

local function entryFromOpts(frame, opts)
    local w = frame.bzEntryWidgets
    if not w then
        local cf = rawget(_G, "CreateFrame")
        w = {
            icon = frame:CreateTexture(nil, "ARTWORK"),
            title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"),
            desc = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
            hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
            open = cf("Button", nil, frame),
        }
        w.open.label = w.open:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        w.open.label:SetPoint("CENTER", w.open, "CENTER", 0, 0)
        frame.bzEntryWidgets = w
    end
    if opts.icon then w.icon:SetTexture(opts.icon) end
    w.title:SetText(subWindowText(opts.title or opts.name or ""))
    local cmd = type(opts.command) == "string" and opts.command ~= "" and opts.command or "/bayzui"
    local summary = subWindowText(opts.desc or opts.description or opts.summary or "")
    w.desc:SetText(summary)
    local customOpen = opts.openLabel ~= nil and opts.openLabel or opts.openText
    if customOpen ~= nil then
        w.open.label:SetText(subWindowText(customOpen))
    else
        w.open.label:SetText(subWindowText({ "설정", "Settings" }))
    end
    if type(opts.onOpen) == "function" then w.open:SetScript("OnClick", opts.onOpen) end
    local other = nil
    local secLabel = opts.secondaryLabel ~= nil and opts.secondaryLabel or opts.mainText
    local secFn = type(opts.onSecondary) == "function" and opts.onSecondary
        or (type(opts.onMain) == "function" and opts.onMain or nil)
    if secLabel and secFn then
        if not w.other then
            local cf = rawget(_G, "CreateFrame")
            w.other = cf("Button", nil, frame)
            w.other.label = w.other:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            w.other.label:SetPoint("CENTER", w.other, "CENTER", 0, 0)
        end
        w.other.label:SetText(subWindowText(secLabel))
        w.other:SetScript("OnClick", secFn)
        w.other:Show()
        other = w.other
    elseif w.other then
        w.other:Hide()
    end
    local ac = type(opts.accent) == "table" and tonumber(opts.accent[1]) and opts.accent
        or (type(opts.addon) == "string" and lib.Accent(opts.addon)) or nil
    lib.Entry(frame, w.icon, w.title, w.desc, w.open, w.hint, cmd, summary, other, ac)
    if customOpen ~= nil then
        w.open.label:SetText(subWindowText(customOpen))
        lib.ControlIcon(w.open, "settings", 18, w.open.label)
    end
    if opts.hint ~= nil or opts.slashHint ~= nil then
        w.hint:SetText(subWindowText(opts.hint ~= nil and opts.hint or opts.slashHint))
    end
    return w
end

function lib.Entry(frame, icon, title, desc, open, hint, command, summary, other, accentOverride)
    if title == nil and type(icon) == "table" and not icon.SetTexture then
        return entryFromOpts(frame, icon)
    end
    if not frame.entryReady then
        icon:ClearAllPoints()
        icon:SetSize(32, 32)
        icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -18)
        title:ClearAllPoints()
        title:SetPoint("LEFT", icon, "RIGHT", 10, 0)
        desc:ClearAllPoints()
        desc:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -14)
        desc:SetJustifyH("LEFT")
        desc:SetWidth(520)
        desc:SetHeight(0)
        desc:SetWordWrap(true)
        if desc.SetNonSpaceWrap then desc:SetNonSpaceWrap(false) end
        desc:SetJustifyV("TOP")
        title:SetHeight(0)
        title:SetWordWrap(false)
        title:SetJustifyH("LEFT")
        open:ClearAllPoints()
        open:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -18)
        if other then
            other:ClearAllPoints()
            other:SetPoint("LEFT", open, "RIGHT", 8, 0)
        end
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -14)
        hint:SetWidth(520)
        hint:SetHeight(0)
        hint:SetWordWrap(true)
        hint:SetJustifyV("TOP")
        if hint.SetNonSpaceWrap then hint:SetNonSpaceWrap(false) end
        hint:SetJustifyH("LEFT")
        frame.entryReady = true
    elseif other then
        other:ClearAllPoints()
        other:SetPoint("LEFT", open, "RIGHT", 8, 0)
    end
    entryFont(title, "GameFontNormalLarge")
    local tint = (type(accentOverride) == "table" and tonumber(accentOverride[1]) and accentOverride)
        or (type(frame.entryAccent) == "table" and tonumber(frame.entryAccent[1]) and frame.entryAccent)
        or lib.Accent(command)
    local card = ensureEntryCard(frame, icon, desc, hint)
    local ac = tint or COLORS.orange
    card.rim:SetColorTexture(STEEL[1] * .22 + ac[1] * .78, STEEL[2] * .22 + ac[2] * .78, STEEL[3] * .22 + ac[3] * .78, .92)
    card.topBar:SetColorTexture(ac[1], ac[2], ac[3], .95)
    card.iconRim:SetColorTexture(STEEL[1] * .45 + ac[1] * .55, STEEL[2] * .45 + ac[2] * .55, STEEL[3] * .45 + ac[3] * .55, .90)
    card.hintBar:SetColorTexture(ac[1], ac[2], ac[3], .80)
    if tint then
        title:SetTextColor(tint[1], tint[2], tint[3])
        open.entryTint = tint
        if other then other.entryTint = tint end
    else
        title:SetTextColor(1, .82, .32)
    end
    entryFont(desc, "GameFontHighlight")
    desc:SetTextColor(.94, .96, 1)
    entryFont(hint, "GameFontHighlightSmall")
    hint:SetTextColor(.70, .79, .91)
    open.entrySecondary=false
    open:SetSize(220,28)
    local label = lib.EntryButton(open, false)
    label:ClearAllPoints()
    label:SetPoint("CENTER",open,"CENTER",0,0)
    label:SetWidth(208)
    if other then
        other:SetSize(220,28)
        local extra=lib.EntryButton(other,true)
        extra:ClearAllPoints()
        extra:SetPoint("CENTER",other,"CENTER",0,0)
        extra:SetWidth(208)
    end
    local value = label:GetText() or ""
    if value:find("설정", 1, true) then
        if type(summary) == "string" then desc:SetText((summary:gsub("[\r\n]+"," "))) end
        label:SetText("설정 (" .. command .. ")")
        hint:SetText("채팅창에 " .. command .. " 명령어를 입력해도 설정을 열 수 있습니다.")
    elseif value:lower():find("settings", 1, true) then
        if (not desc:GetText() or desc:GetText()=="") and type(summary) == "string" then desc:SetText(summary) end
        label:SetText("Settings (" .. command .. ")")
        hint:SetText("Type " .. command .. " in chat to open settings.")
    end
    lib.ControlIcon(open, "settings", 18, label)
end

-- Action hints belong to the widget. Never hook native item or unit tooltips.
local widgetNames = {
    chat={"채팅 번역","Chat Translator"}, group={"파티 찾기","Group Finder"},
    errors={"오류 수집기","Error Catcher"}, tracker={"퀘스트 추적","Quest Tracker"},
    today={"오늘의 퀘스트","Today's Quests"}, utility={"유틸바","Utility Bar"},
    spells={"주문 관리","Buff & Dispel"}, gear={"추천 장비","Best Gear Finder"},
    dungeon={"던전 길잡이","Dungeon Route Guide"}, fishing={"스마트 낚시","Smart Fishing"},
    forms={"드루이드 변신","Druid Forms"}, tooltip={"툴팁","Tooltip"},
    flight={"비행 지도","Flight Map"}, map={"지도 검색","Map Finder"},
    xp={"경험치","Experience"},unit={"유닛 프레임","Unit Frames"}
}
local controls = {
    shiftRight={"Shift + 오른쪽 클릭","Shift + right-click"},
    left={"왼쪽 클릭","Left-click"}, right={"오른쪽 클릭","Right-click"},
    drag={"드래그","Drag"}, ctrl={"Ctrl + 드래그","Ctrl + drag"},
    free={"Shift + 드래그","Shift + drag"},
    wheel={"마우스 휠","Mouse wheel"}, scale={"Ctrl + 휠","Ctrl + wheel"},
    lock={"자물쇠","Lock icon"}, reorder={"분류 드래그","Drag category"},
    hide={"아이콘 ×","Icon ×"}, buff={"버프 아이콘","Buff icon"}
}
local actions = {
    session={"세션 초기화","Reset session"},align={"자동 정렬","Auto-align"},
    settings={"설정 열기","Open settings"}, toggle={"설정 열기/닫기","Toggle settings"},
    move={"아이콘 이동","Move icon"}, window={"창 이동","Move window"},
    snap={"아이콘 이동 · 가까이 놓으면 정렬","Move and snap to nearby icons"},
    free={"자유 배치","Move freely"},
    reset={"아이콘 위치 초기화","Reset icon position"},
    words={"미등록 표현 보기","Show unknown phrases"}, party={"파티 찾기 열기","Open group finder"},
    errors={"오류 목록 열기/닫기","Toggle error list"}, gear={"추천 장비 열기/닫기","Toggle gear guide"},
    dungeon={"공략 지도 열기/닫기","Toggle dungeon guide"}, route={"공략 지도 열기","Open dungeon guide"},
    today={"오늘의 퀘스트 열기/닫기","Toggle today's quests"}, fish={"낚시 시작/종료","Start/finish fishing"},
    journal={"낚시 일지 열기","Open fishing journal"}, forms={"변신","Shapeshift"},
    quick={"빠른 설정","Quick settings"}, fold={"목록 접기/펼치기","Collapse/expand list"},
    scroll={"목록 스크롤","Scroll list"}, resize={"크기 조절","Adjust scale"},
    order={"잠금 해제 후 순서 변경","Unlock to reorder"}, hide={"잠금 해제 후 숨기기","Unlock to hide"},
    lock={"창 잠금/해제","Lock/unlock window"}, choose={"왼쪽 버프 변경","Change left buff"},
    cast={"왼쪽 클릭으로 버프, 오른쪽 클릭으로 해제","Left-click to buff, right-click to cleanse"}
}
function lib.WidgetTip(owner,key,status,rows,locale)
    local t=GameTooltip
    if not t or owner.dragging then return end
    local lang=locale or (GetLocale and GetLocale())
    local i=(lang=="koKR" or lang=="ko") and 1 or 2
    local name=widgetNames[key][i]
    local closeToTop=owner.GetTop and UIParent and UIParent.GetHeight and owner:GetTop()
    local h=closeToTop and UIParent:GetHeight()
    t:SetOwner(owner, h and h-closeToTop<196 and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
    t:SetText("BayzUI  ·  "..name,1,1,1,1,true)
    if type(t.AddLine)~="function" then t:Show();return end
    if type(status)=="string" then status={status} end
    for _,line in ipairs(status or {}) do
        if line and line~="" then t:AddLine(line,1,.82,.36,true) end
    end
    for _,row in ipairs(rows) do
        if row then
            local snap=owner.launcherSlot and row[1]=="drag"
            local action=actions[snap and "snap" or row[2]]
            local label=controls[row[1]][i]
            local value=(action and action[i] or row[2])..(row[3] or "")
            t:AddLine("|cff80d9ff"..label.."|r  "..value,.92,.95,1,true)
            if snap then t:AddLine("|cff80d9ff"..controls.free[i].."|r  "..actions.free[i],.92,.95,1,true) end
        end
    end
    t:Show()
end
function lib.HideWidgetTip(owner)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end
function lib.WidgetHelp(owner,key,rows,locale)
    owner:SetScript("OnEnter",function(self)
        lib.WidgetTip(self,key,nil,rows,locale and locale())
    end)
    owner:SetScript("OnLeave",lib.HideWidgetTip)
    owner:HookScript("OnHide",lib.HideWidgetTip)
    owner:HookScript("OnDragStart",lib.HideWidgetTip)
end
]====], "@BayzUILook/Look.lua")
if not _bzFn then error(_bzErr) end
return _bzFn(LIB_VERSION, ...)
