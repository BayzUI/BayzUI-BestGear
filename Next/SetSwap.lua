local ADDON, ns = ...

local type, ipairs, pcall, rawget, format = type, ipairs, pcall, rawget, string.format

local Core = ns.Core

-- Puts on an equipment set of the game when the talent spec or the kind of place changes. Off until the player turns
-- it on and picks a set. Only a change does anything: logging in, reloading and picking a set never touch the gear,
-- and gear the player puts on afterwards stays.
local Swap = {}
ns.SetSwap = Swap

Swap.KEYS = { "spec1", "spec2", "dungeon", "raid", "pvp", "world" }
local PLACES = { none = "world", party = "dungeon", raid = "raid", pvp = "pvp", arena = "pvp" }
local PREFIX = "|cffF1BD57BayzUI - Best Gear|r: "
local SETTLE, RETRY, TRIES = 1.5, 1, 6
local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

Core.Defaults({ setSwap = false, setSwapSets = {} })

local place, spec
local waiting, tries = false, 0

local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if not ok or Core.Secret(a) then return nil end
    return a, b, c, d, e, f, g, h
end

local function sets()
    local api = rawget(_G, "C_EquipmentSet")
    return type(api) == "table" and api or {}
end

function Swap.Specs()
    local api = rawget(_G, "C_SpecializationInfo")
    local fn = type(api) == "table" and api.GetActiveSpecGroup or rawget(_G, "GetActiveSpecGroup")
        or rawget(_G, "GetActiveTalentGroup")
    return Core.Num(ask(fn))
end

function Swap.Place()
    local _, kind = ask(rawget(_G, "IsInInstance"))
    kind = Core.Str(kind)
    return kind and (PLACES[kind] or "other") or nil
end

local function row(make)
    local key = ns.player and ns.player.key
    local all = ns.db and ns.db.setSwapSets
    if not key or type(all) ~= "table" then return nil end
    if type(all[key]) ~= "table" and make then all[key] = {} end
    return type(all[key]) == "table" and all[key] or nil
end

function Swap.Get(key)
    local mine = row()
    return mine and mine[key] or ""
end

function Swap.Set(key, name)
    local mine = row(true)
    if not mine then return false end
    mine[key] = type(name) == "string" and name ~= "" and name or nil
    return true
end

function Swap.Names()
    local names, ids = {}, ask(sets().GetEquipmentSetIDs)
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local name = Core.Str(ask(sets().GetEquipmentSetInfo, id))
        if name and name ~= "" then names[#names + 1] = name end
    end
    return names
end

-- the set for where the player is now: the place first, then the spec
function Swap.Wanted()
    local mine = row()
    if not mine then return nil end
    return place and mine[place] or spec and mine["spec" .. spec] or nil
end

local function say(ko, en, ...)
    print(PREFIX .. format(ns.T(ko, en), ...))
end

local function holdsPole()
    local id = Core.Num(ask(rawget(_G, "GetInventoryItemID"), "player", 16))
    if not id then return false end
    local item = rawget(_G, "C_Item")
    local fn = type(item) == "table" and item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
    local _, _, _, _, _, class, sub = ask(fn, id)
    return class == 2 and sub == 20 or class == 19 and sub == 10
end

local function casting()
    return ask(rawget(_G, "UnitCastingInfo"), "player") or ask(rawget(_G, "UnitChannelInfo"), "player")
end

local function locked()
    for _, slot in ipairs(GEAR_SLOTS) do
        if ask(rawget(_G, "IsInventoryItemLocked"), slot) then return true end
    end
    return false
end

local function attempt()
    if not waiting then return end
    if not (ns.db and ns.db.setSwap == true) then waiting = false return end
    -- Combat, or a fishing pole in hand: the fishing addon puts the old gear back itself. Both end with an event.
    -- So does being dead.
    if Core.InCombat() or holdsPole() or ask(rawget(_G, "UnitIsDeadOrGhost"), "player") then return end
    local name = Swap.Wanted()
    if not name then waiting = false return end
    if casting() then                                       -- however long it takes: a cast ends by itself
        tries = 0
        Core.Defer(attempt, attempt, RETRY)
        return
    end
    if locked() then
        tries = tries + 1
        if tries < TRIES then
            Core.Defer(attempt, attempt, RETRY)
        else
            waiting = false
            say("장비 세트 '%s'을(를) 입지 못했습니다.", "Could not put on equipment set '%s'.", name)
        end
        return
    end
    waiting = false
    local id = Core.Num(ask(sets().GetEquipmentSetID, name))
    if not id then
        say("장비 세트 '%s'을(를) 찾지 못해 바꾸지 않았습니다.", "Equipment set '%s' was not found; nothing was changed.", name)
        return
    end
    local _, _, _, worn, _, _, _, missing = ask(sets().GetEquipmentSetInfo, id)
    if worn == true then return end
    if (Core.Num(missing) or 0) > 0 then
        say("장비 세트 '%s'에 가방에 없는 장비가 있어 바꾸지 않았습니다.",
            "Equipment set '%s' has items you are not carrying; nothing was changed.", name)
        return
    end
    if ask(sets().UseEquipmentSet, id) == false then
        say("장비 세트 '%s'을(를) 입지 못했습니다.", "Could not put on equipment set '%s'.", name)
    else
        say("장비 세트 '%s'을(를) 입었습니다.", "Put on equipment set '%s'.", name)
    end
end

local function again()
    if waiting then
        tries = 0
        Core.Defer(attempt, attempt, SETTLE)
    end
end

local function look(quiet)
    local newPlace, newSpec = Swap.Place() or place, Swap.Specs() or spec
    if ask(rawget(_G, "UnitIsDeadOrGhost"), "player") then newPlace = place end
    local before = Swap.Wanted()
    -- a value the game had not told yet is a first look, not a change
    local moved = place ~= nil and newPlace ~= place or spec ~= nil and newSpec ~= spec
    place, spec = newPlace, newSpec
    if quiet or not moved then return end
    local now = Swap.Wanted()
    waiting = ns.db ~= nil and ns.db.setSwap == true and now ~= nil and (now ~= before or waiting)
end

function Swap.SetOn(on)
    if not ns.db then return end
    ns.db.setSwap = on == true
    waiting = false
end

local function changed()
    look(false)
    again()
end

Core.Ready(function()
    look(true)
    Core.On("PLAYER_ENTERING_WORLD", function(_, login, reload)
        look(login == true or reload == true)
        again()
    end)
    for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        Core.On(event, changed)
    end
    Core.On("PLAYER_REGEN_ENABLED", again)
    Core.On("PLAYER_EQUIPMENT_CHANGED", function(_, slot) if slot == 16 then again() end end)
end)
