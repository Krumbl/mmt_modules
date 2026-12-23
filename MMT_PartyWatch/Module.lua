-- MMT module: Party Watch.
--
-- See what the team is doing: a cast bar on each party frame and the
-- abilities each member used last, as icons next to the frame that slide
-- away and fade.
--
-- Frames (Frames.lua): HUF's party frames when HUF is loaded, else
-- Blizzard's party frames, else a free-standing column (Shift + drag).
-- Party only: in a raid nothing shows.
--
-- This client reserves the combat log for the Blizzard UI and hides many
-- values in combat (secret values). So everything comes from the unit spell
-- cast events of player and party1-4. Secret names, icons and times go
-- straight into the widgets, which accept them; only comparisons (the ignore
-- list) skip them.
--
-- Files: Cast.lua (one cast bar), Activity.lua (one row of recent icons),
-- Frames.lua (which frame each unit gets, events, test mode), Settings.lua.

local _, mod = ...
local MMT = MMT

-- Was called Team Watch (MMT_TeamWatch) up to 0.1.0: its settings move to the new name, in
-- every profile. Runs while the file loads, so before MMT fills in the defaults.
local function Move(t, old, new)
    if type(t) ~= "table" or t[old] == nil then return end
    if type(t[new]) == "table" and type(t[old]) == "table" then
        for k, v in pairs(t[old]) do if t[new][k] == nil then t[new][k] = v end end
    elseif t[new] == nil then
        t[new] = t[old]
    end
    t[old] = nil
end
if type(MMTDB) == "table" then
    Move(MMTDB.moduleData, "TeamWatch", "PartyWatch")
    for _, p in pairs(type(MMTDB.profiles) == "table" and MMTDB.profiles or {}) do
        Move(p.modules, "TeamWatch", "PartyWatch")
        Move(type(p.teamWindows) == "table" and p.teamWindows.except, "teamwatch", "partywatch")   -- where it shows
    end
end

local M = MMT.NewModule({
    name = "PartyWatch",
    title = "Party Watch",
    description = "See what the team is doing: cast bars on the party frames and their recent abilities next to them.",
    sync = true,
    positions = { "point" },
    defaults = {
        -- who and where
        members = {},          -- [team key] = false: nothing for this member (all on by default, the lead too)
        others = false,        -- group members outside the team
        attach = "AUTO",       -- AUTO (HUF, else Blizzard) | HUF | BLIZZARD | FREE
        point = { "LEFT", "LEFT", 360, 120 },   -- the free-standing column
        locked = false,
        sendInstants = true,   -- tell the team about my instant casts (the game shows them no events)

        -- cast bars
        castShow = true,
        castPosition = "FRAME", -- FRAME (over the power bar) | BELOW | ABOVE
        castIcon = "LEFT",      -- LEFT | RIGHT | OFF
        castName = true,
        castTime = true,
        castInterrupt = true,   -- "Interrupted" for a moment when someone interrupts
        castHeight = 16,
        castWidth = 0,          -- 0: as wide as the frame
        castX = 0,
        castY = 0,
        castInset = 2,          -- on the frame: gap to its border
        castBgAlpha = 1,        -- background opacity (0: only the fill shows)
        castColor = { r = 0.91, g = 0.64, b = 0.23 },
        channelColor = { r = 0.37, g = 0.68, b = 0.42 },
        interruptColor = { r = 0.72, g = 0.15, b = 0.11 },
        failedColor = { r = 0.48, g = 0.50, b = 0.53 },

        -- recent activity
        actShow = true,
        actDirection = "LEFT",  -- LEFT | RIGHT | UP | DOWN of the frame
        actCount = 6,
        actSize = 26,
        actSpacing = 3,
        actFade = 8,            -- seconds; 0: never
        actSlide = 0.25,        -- seconds for one step
        actX = -4,
        actY = 0,
        actMarkInterrupt = true,
        actCombatOnly = false,
        actInstants = true,     -- instant spells among the icons (party members': from their TWI messages)
        actTooltips = true,
        ignore = {              -- [spell name] = true; false: taken off the list
            ["Auto Attack"] = true, ["Attack"] = true, ["Auto Shot"] = true, ["Shoot"] = true,
        },
        ignoreIcons = {},       -- [spell name] = icon, for the list on the settings page
    },
})
mod.M = M

mod.UNITS = { "player", "party1", "party2", "party3", "party4" }

local Safe, IsSecret = MMT.Safe, MMT.IsSecret
mod.IsSecret = IsSecret

-- Secret values (in combat: spell IDs, names, icons of other units) raise an
-- error when compared or tested (`v == nil`, `v and ...`): only type() and
-- IsSecret() may look at them. They can still go into widgets (SetTexture).

-- a value that can be compared, or nil
function mod.Plain(v)
    if IsSecret(v) or type(v) == "nil" then return nil end
    return v
end

-- there at all (also a secret value)
function mod.Has(v) return IsSecret(v) or type(v) ~= "nil" end

-- spells that never go into the activity row (compared only when readable)
local IGNORE_IDS = { [6603] = true, [75] = true, [5019] = true }   -- Auto Attack, Auto Shot, Shoot

function mod.SpellTexture(spellID)
    if not mod.Has(spellID) then return nil end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, t = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and mod.Has(t) then return t end
    end
    if GetSpellTexture then
        local ok, t = pcall(GetSpellTexture, spellID)
        if ok and mod.Has(t) then return t end
    end
    if C_Spell and C_Spell.GetSpellInfo then   -- the info table's iconID
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and mod.Has(info.iconID) then return info.iconID end
    end
end

function mod.SpellName(spellID)
    if not mod.Has(spellID) then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, spellID)
        if ok and mod.Has(n) then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, spellID)
        if ok and mod.Has(n) then return n end
    end
end

function mod.Ignored(spellID, name)
    local id = mod.Plain(spellID)
    if id and IGNORE_IDS[id] then return true end
    local n = mod.Plain(name)
    return n ~= nil and M.db.ignore[n] == true
end

-- a spell's icon by name or ID (readable values only), or nil when the game
-- doesn't know it
function mod.IconFor(spell)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spell)
        if ok and type(info) == "table" and mod.Plain(info.iconID) then return info.iconID end
    end
    return mod.Plain(mod.SpellTexture(spell))
end

-- the icon shown in the ignore list: kept when the spell was added, else looked up by name
function mod.IgnoredIcon(name)
    local icon = M.db.ignoreIcons[name]
    if not icon then
        icon = mod.IconFor(name)
        if icon then M.db.ignoreIcons[name] = icon end
    end
    return icon
end

-- onto the ignore list: a name, a spell ID or a spell link ("[Frostbolt]");
-- a spell the game knows gets its own spelling and its icon. icon: from the
-- activity row (Shift-click). Returns the name, or nil.
function mod.AddIgnored(text, icon)
    text = mod.Plain(text)
    if type(text) ~= "string" then return nil end
    text = text:match("%[(.-)%]") or text
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local id = tonumber(text)
    local name = id and mod.Plain(mod.SpellName(id)) or text
    if not id and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, text)
        if ok and type(info) == "table" and type(mod.Plain(info.name)) == "string" then name = info.name end
    end
    if not name then MMT.Print("Party Watch: no spell with the ID %s.", text) return nil end
    M.db.ignore[name] = true
    M.db.ignoreIcons[name] = mod.Plain(icon) or mod.IconFor(id or name)
    MMT.Print("Party Watch: %s won't show any more (settings, Recent Activity).", name)
    if mod.RefreshPage then mod.RefreshPage() end
    return name
end

function mod.IgnoredList()
    local list = {}
    for name, on in pairs(M.db.ignore) do
        if on then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

---------------------------------------------------------------------------
-- Members: a unit's team key, and whether it gets bars
---------------------------------------------------------------------------
local keyOf = {}   -- [unit] = team key, or false (not in the team)

function mod.KeyOf(unit)
    local name, realm = Safe(UnitName, unit)
    if not name then return keyOf[unit] or nil end   -- hidden right now: the last one known
    local key = (realm and realm ~= "" and MMT.Resolve(name .. "-" .. realm)) or MMT.Resolve(name)
    keyOf[unit] = key or false
    return key
end

function mod.ForgetUnits() wipe(keyOf) end

function mod.MemberOn(key)
    return M.db.members[key] ~= false
end

function mod.Wanted(unit)
    if not Safe(UnitExists, unit) then return false end
    local key = mod.KeyOf(unit)
    if key then return mod.MemberOn(key) end
    return M.db.others and true or false
end

-- team order of a unit (free column); outsiders last
function mod.Order(unit)
    local key = mod.KeyOf(unit)
    local m = key and MMT.db and MMT.db.team and MMT.db.team[key]
    return m and m.order or 100
end
