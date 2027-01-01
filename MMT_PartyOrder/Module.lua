-- MMT module: Party Order.
--
-- Puts Blizzard's party frames in the order of the team's character slots
-- (MMT.db.team[key].order). The frames are only moved: units, clicks and
-- party1-4 in macros stay the game's. Switching the module on is the setting.
--
-- Files: Order.lua (moves the frames, events).

local _, mod = ...
local MMT = MMT

local M = MMT.NewModule({
    name = "PartyOrder",
    title = "Party Order",
    description = "Blizzard's party frames in the order of your team's character slots.",
    defaults = {},
})
mod.M = M

local Safe = MMT.Safe

local keyOf = {}   -- [unit] = team key, or false (not in the team)

local function KeyOf(unit)
    local name, realm = Safe(UnitName, unit)
    if not name then return keyOf[unit] or nil end   -- hidden right now: the last one known
    if MMT.IsSecret(realm) then realm = nil end
    local key = (realm and realm ~= "" and MMT.Resolve(name .. "-" .. realm)) or MMT.Resolve(name)
    keyOf[unit] = key or false
    return key
end

function mod.ForgetUnits() wipe(keyOf) end

-- a unit's character slot; outsiders last
function mod.Slot(unit)
    local key = KeyOf(unit)
    local m = key and MMT.db and MMT.db.team and MMT.db.team[key]
    return m and m.order or 1000
end

M.Page = function(_, page)
    local H = MMT.ConfigHelpers
    local top = H.Intro(page, "Blizzard's party frames in the order of your team's character slots. Switch the module off for the game's own order.")
    local _, col = H.Tile(page, 0, top, H.TILE_W, 220, "Good to know", "Interface\\Icons\\INV_Misc_GroupNeedMore")
    col:Note("Raid-style party frames include your own character; the portrait frames show only the others.")
    col:Note("Frames can't move in combat: a change shows when the fight ends.")
    col:Note("Only the place on screen changes. party1 to party4 in macros and key bindings stay the game's.")
    col:Note("Characters outside the team come last.")
end
