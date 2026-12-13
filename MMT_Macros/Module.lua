-- MMT module: Macros.
--
-- Macros written in a file outside the game. Every character gets the ones
-- for its class, spec and zone, with the team's names filled in, as real WoW macros.
--
-- The macros come from other addons, normally MMT_MyMacros:
--   MMT.AddMacros("My macros", {
--       { name = "mmtmHeal", class = "PRIEST", body = [[
--           #showtooltip
--           /cast [@{leader}] Heal]] },
--   })
-- All fields and variables: MMT_MyMacros/Macros.example.lua.
--
-- {FTL} and {FOLLOW} are the core's (MMT.FTLResolve, FTL.lua); its FTL macros
-- stay its own: account macros with one text for everybody, edited in game.
--
-- Files: Spec.lua (the talent tree), Resolve.lua (zone, which entry, variables), Write.lua (the WoW
-- macros), Viewer.lua (the macros on the settings page), Settings.lua.

local _, mod = ...
local MMT = MMT

local M = MMT.NewModule({
    name = "Macros",
    title = "Macros",
    description = "Macros per class and zone with team variables, written in a file outside the game (MMT_MyMacros).",
    sync = true,
    defaults = {
        zoneMode = "auto",   -- auto | dungeon | world
        setsOff = {},        -- [set name] = true: none of its macros are used
    },
})
mod.M = M

mod.PREFIX = "mmtm"      -- names this module owns, apart from MMT's and the player's own macros
mod.MAX_NAME = 16
mod.MAX_BODY = 255

mod.sets = {}            -- { name, entries }, in load order
mod.loadProblems = {}    -- entries that were refused

---------------------------------------------------------------------------
-- MMT.AddMacros: checks and stores one set
---------------------------------------------------------------------------
local CLASSES = {
    WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, DEATHKNIGHT = true,
    SHAMAN = true, MAGE = true, WARLOCK = true, MONK = true, DRUID = true, DEMONHUNTER = true, EVOKER = true,
}
local ZONES = { dungeon = true, world = true }
local FIELDS = { name = true, body = true, class = true, spec = true, zone = true, icon = true, account = true }

-- no indentation and no empty lines, so a body can be laid out freely in the file
local function CleanBody(body)
    local lines = {}
    for line in (body:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" then lines[#lines + 1] = line end
    end
    return table.concat(lines, "\n")
end

-- the entry as it is used, or nil and what's wrong with it
local function Check(e)
    if type(e) ~= "table" then return nil, "not a { name = ..., body = ... } entry" end
    if type(e.name) ~= "string" or e.name == "" then return nil, "no name" end
    if e.name:sub(1, #mod.PREFIX) ~= mod.PREFIX then return nil, ("the name must start with \"%s\""):format(mod.PREFIX) end
    if #e.name > mod.MAX_NAME then return nil, ("the name is longer than %d characters"):format(mod.MAX_NAME) end
    if type(e.body) ~= "string" then return nil, "no body" end
    for field in pairs(e) do
        if not FIELDS[field] then return nil, ("unknown field \"%s\""):format(tostring(field)) end
    end
    local class = e.class and tostring(e.class):upper() or nil
    if class and not CLASSES[class] then return nil, ("unknown class \"%s\""):format(tostring(e.class)) end
    local spec
    if e.spec then
        if not class then return nil, "a spec needs a class too" end
        for _, name in ipairs(mod.SPECS[class] or {}) do
            if name:lower() == tostring(e.spec):lower() then spec = name end
        end
        if not spec then return nil, ("unknown spec \"%s\" for %s"):format(tostring(e.spec), class) end
    end
    local zone = e.zone and tostring(e.zone):lower() or nil
    if zone and not ZONES[zone] then return nil, ("unknown zone \"%s\" (dungeon or world)"):format(tostring(e.zone)) end
    return { name = e.name, body = CleanBody(e.body), class = class, spec = spec, zone = zone,
        icon = e.icon, account = e.account and true or false }
end

function MMT.AddMacros(setName, entries)
    assert(type(setName) == "string" and type(entries) == "table",
        "MMT.AddMacros(\"name of the set\", { macros }) expected")
    local set
    for _, s in ipairs(mod.sets) do if s.name == setName then set = s end end
    if not set then
        set = { name = setName, entries = {} }
        mod.sets[#mod.sets + 1] = set
    end
    for i, e in ipairs(entries) do
        local entry, problem = Check(e)
        if entry then
            set.entries[#set.entries + 1] = entry
        else
            local label = type(e) == "table" and type(e.name) == "string" and e.name or ("entry " .. i)
            mod.loadProblems[#mod.loadProblems + 1] = ("%s (%s): %s"):format(label, setName, problem)
        end
    end
    if M.enabled then mod.Schedule() end
end

-- A macro's name for lists: without the prefix if it is one from a set, any
-- other name as it is. Other modules use it too (Team Layout).
function MMT.MacroLabel(name)
    if name:sub(1, #mod.PREFIX) == mod.PREFIX and #name > #mod.PREFIX then
        for _, set in ipairs(mod.sets) do
            for _, e in ipairs(set.entries) do
                if e.name == name then return name:sub(#mod.PREFIX + 1) end
            end
        end
    end
    return name
end

function mod.IsSetOn(name) return not (M.db and M.db.setsOff[name]) end

function mod.SetSetOn(name, on)
    M.db.setsOff[name] = not on   -- false, not nil: a sync then switches it back on too
    mod.Schedule()
end

---------------------------------------------------------------------------
-- When the macros are written: many of these come in bursts
---------------------------------------------------------------------------
mod.Schedule = MMT.Coalesce(function()
    if M.enabled then mod.Write() end
end, 1)
local function Schedule() mod.Schedule() end

M.OnEnable = Schedule
M.OnProfileChanged = Schedule
M.OnSyncReceived = function() mod.ZoneChanged() end

M:On("PLAYER_ENTERING_WORLD", function() mod.ZoneChanged() end)
M:On("GROUP_ROSTER_UPDATE", Schedule)         -- {FOLLOW}
M:On("PLAYER_REGEN_ENABLED", function() if mod.pending then mod.Schedule() end end)
M:On("TRAIT_CONFIG_UPDATED", Schedule)        -- talents: the spec
M:Listen("TEAM_CHANGED", Schedule)
M:Listen("FTL_LEADER", Schedule)
M:Listen("FTL_MACROS_CHANGED", Schedule)      -- follow mode, name format, ... on the FTL page
M:Listen("FOLLOW_MODE_CHANGED", Schedule)     -- MMT versions with MMT.SetFollowMode

---------------------------------------------------------------------------
-- Zone mode: settings page, /mmtmacros zone, and a button in Quick Settings
---------------------------------------------------------------------------
local ZONE_NAMES = { dungeon = "Dungeon", world = "World" }

function mod.ZoneModes()
    return {
        { value = "auto", text = ("Auto (%s)"):format(ZONE_NAMES[mod.ZoneHere()]), tip = "By where the character is" },
        { value = "dungeon", text = "Dungeon", tip = "Dungeon macros everywhere" },
        { value = "world", text = "World", tip = "World macros everywhere" },
    }
end

-- the mode, or on auto the place, changed: macros and the Quick Settings box
function mod.ZoneChanged()
    MMT.Fire("MACRO_ZONE_CHANGED")
    mod.Schedule()
end

function mod.SetZoneMode(mode)
    if not M.db or (mode ~= "auto" and not ZONES[mode]) then return false end
    M.db.zoneMode = mode
    mod.ZoneChanged()
    return true
end

if MMT.AddQuickToggle then
    MMT.AddQuickToggle{
        id = "macrozone",
        label = "Macros",
        title = "Macros: zone",
        tip = "Switches which macros the team has: by zone, or always the dungeon or world ones (Macros module).",
        modes = function() return mod.ZoneModes() end,
        get = function() return M.db and M.db.zoneMode or "auto" end,
        set = function(mode) mod.SetZoneMode(mode) end,
        event = "MACRO_ZONE_CHANGED",
    }
end

SLASH_MMTMACROS1 = "/mmtmacros"
SlashCmdList.MMTMACROS = function(msg)
    if not M.enabled then MMT.Print("Macros: the module is switched off (/mmt > Modules).") return end
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if cmd == "" then
        mod.Write(true)
    elseif cmd == "show" then
        MMT.ToggleConfig("mod:Macros")
    elseif cmd == "zone" and mod.SetZoneMode(arg) then
        MMT.Print("Macros: zone %s on this character.", arg)
    else
        MMT.Print("/mmtmacros - write the macros now; /mmtmacros show - see them; /mmtmacros zone auto, dungeon or world")
    end
end
